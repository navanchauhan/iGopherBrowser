import SwiftDiagnostics
import SwiftSyntax
import SwiftSyntaxBuilder
import SwiftSyntaxMacros

/// A stored property of a model class, as far as its syntax tells.
private struct StoredProperty {
    let declaration: VariableDeclSyntax
    let name: String
    let isConstant: Bool
    let hasDefault: Bool
    /// `nil` when the property can be saved. Otherwise why it is not.
    var unsavedReason: String?
    var isTransient = false
    /// The observer that reports edits, if one can be added.
    var observer: String?

    var isSaved: Bool { unsavedReason == nil && !isTransient && !(isConstant && hasDefault) }
    var reference: String { "self.\(name)" }
    var key: String { name.trimmingCharacters(in: "`") }

    static func all(in declaration: some DeclGroupSyntax) -> [StoredProperty] {
        declaration.memberBlock.members.compactMap { $0.decl.as(VariableDeclSyntax.self) }.flatMap(properties)
    }

    static func properties(of variable: VariableDeclSyntax) -> [StoredProperty] {
        let modifiers = Set(variable.modifiers.map(\.name.text))
        guard modifiers.isDisjoint(with: ["static", "class"]) else { return [] }
        let isConstant = variable.bindingSpecifier.tokenKind == .keyword(.let)
        let attributes = variable.attributes.compactMap { $0.as(AttributeSyntax.self)?.attributeName.trimmedDescription }
        let isWrapped = attributes.contains { $0 != "Transient" && $0 != "_ModelProperty" && !$0.hasPrefix("available") }

        return variable.bindings.compactMap { binding in
            var observers: Set<String> = []
            if let block = binding.accessorBlock {
                guard case .accessors(let list) = block.accessors else { return nil }
                observers = Set(list.map(\.accessorSpecifier.text))
                guard observers.isSubset(of: ["willSet", "didSet"]) else { return nil }
            }
            let name = binding.pattern.as(IdentifierPatternSyntax.self)?.identifier.text
            var property = StoredProperty(
                declaration: variable, name: name ?? binding.pattern.trimmedDescription, isConstant: isConstant,
                hasDefault: binding.initializer != nil || (!isConstant && isOptional(typeAnnotation(binding, in: variable)))
            )
            property.isTransient = attributes.contains("Transient")
            if name == nil {
                property.unsavedReason = "it is declared as a tuple"
            } else if modifiers.contains("lazy") {
                property.unsavedReason = "it is lazy"
            } else if !modifiers.isDisjoint(with: ["weak", "unowned"]) {
                property.unsavedReason = "it does not own its value"
            } else if !isConstant, !isWrapped, variable.bindings.count == 1 {
                property.observer = ["didSet", "willSet"].first { !observers.contains($0) }
            }
            return property
        }
    }

    /// In `var a, b: Int` only the last name carries the type.
    private static func typeAnnotation(_ binding: PatternBindingSyntax, in variable: VariableDeclSyntax) -> TypeSyntax? {
        if let type = binding.typeAnnotation?.type { return type }
        guard binding.initializer == nil else { return nil }
        let later = variable.bindings.drop { $0.id != binding.id }
        return later.first { $0.typeAnnotation != nil }?.typeAnnotation?.type
    }

    private static func isOptional(_ type: TypeSyntax?) -> Bool {
        guard let type else { return false }
        return type.is(OptionalTypeSyntax.self) || type.is(ImplicitlyUnwrappedOptionalTypeSyntax.self)
    }
}

private extension String {
    func trimmingCharacters(in character: Character) -> String {
        String(drop { $0 == character }.reversed().drop { $0 == character }.reversed())
    }
}

private struct ModelMessage: DiagnosticMessage {
    let message: String
    let severity: DiagnosticSeverity
    var diagnosticID: MessageID { MessageID(domain: "SwiftDataMacros", id: "model") }
}

private extension MacroExpansionContext {
    func report(_ message: String, at node: some SyntaxProtocol, severity: DiagnosticSeverity = .warning) {
        diagnose(Diagnostic(node: Syntax(node), message: ModelMessage(message: message, severity: severity)))
    }
}

/// Generates what a model needs to be saved to disk and read back:
/// - `_omniEncode(to:)`, which hands over every stored property;
/// - `init(_omniValues:)`, which falls back to a property's default value when the file lacks it;
/// - `@_ModelProperty` on each stored property, which reports edits.
public struct ModelMacro: MemberMacro, MemberAttributeMacro, ExtensionMacro {
    public static func expansion(
        of attribute: AttributeSyntax,
        providingMembersOf declaration: some DeclGroupSyntax,
        conformingTo protocols: [TypeSyntax],
        in context: some MacroExpansionContext
    ) throws -> [DeclSyntax] {
        guard declaration.is(ClassDeclSyntax.self) else {
            context.report("@Model can only be used on a class", at: attribute, severity: .error)
            return []
        }
        let properties = StoredProperty.all(in: declaration)
        for property in properties {
            if let reason = property.unsavedReason, !property.isTransient {
                context.report("'\(property.name)' is not saved because \(reason)", at: property.declaration)
            } else if property.isTransient, !property.hasDefault {
                context.report("@Transient property '\(property.name)' must have a default value",
                               at: property.declaration, severity: .error)
            }
        }
        for member in declaration.memberBlock.members where member.decl.is(IfConfigDeclSyntax.self) {
            context.report("Properties inside #if are not saved", at: member)
        }

        let saved = properties.filter(\.isSaved)
        let access = accessModifier(of: declaration)
        // Properties without a default come first. Only then can the others be read back as
        // their own fallback.
        let required = saved.filter { !$0.hasDefault }.map { "\($0.reference) = try values.value(\"\($0.key)\")" }
        let defaulted = saved.filter(\.hasDefault).map {
            "\($0.reference) = try values.value(\"\($0.key)\", default: \($0.reference))"
        }
        let encoded = saved.map { "values.set(\"\($0.key)\", \($0.reference))" }
        let reportsEveryEdit = saved.allSatisfy { $0.isConstant || $0.observer != nil }

        var members: [DeclSyntax] = [
            """
            \(raw: access)required init(_omniValues values: _ModelValues) throws {
                \(raw: (required + defaulted).joined(separator: "\n    "))
            }
            """,
            """
            \(raw: access)func _omniEncode(to values: _ModelEncoder) {
                \(raw: encoded.joined(separator: "\n    "))
            }
            """,
            "\(raw: access)static var _omniReportsEveryEdit: Bool { \(raw: reportsEveryEdit) }",
        ]
        // A generated initializer replaces the one a class gets for free.
        let hasInitializer = declaration.memberBlock.members.contains { $0.decl.is(InitializerDeclSyntax.self) }
        if !hasInitializer, properties.allSatisfy(\.hasDefault) {
            members.append("init() {}")
        }
        return members
    }

    public static func expansion(
        of attribute: AttributeSyntax,
        attachedTo declaration: some DeclGroupSyntax,
        providingAttributesFor member: some DeclSyntaxProtocol,
        in context: some MacroExpansionContext
    ) throws -> [AttributeSyntax] {
        guard let variable = member.as(VariableDeclSyntax.self) else { return [] }
        let properties = StoredProperty.properties(of: variable)
        return properties.contains { $0.isSaved && $0.observer != nil } ? ["@_ModelProperty"] : []
    }

    public static func expansion(
        of attribute: AttributeSyntax,
        attachedTo declaration: some DeclGroupSyntax,
        providingExtensionsOf type: some TypeSyntaxProtocol,
        conformingTo protocols: [TypeSyntax],
        in context: some MacroExpansionContext
    ) throws -> [ExtensionDeclSyntax] {
        // SwiftData models are `Identifiable` and `Hashable`, so apps pass them to `ForEach`
        // and arrays of them to `onChange(of:)`. The compiler lists here only the
        // conformances that the model does not declare itself.
        let access = accessModifier(of: declaration)
        let isolation = conformanceIsolation(of: declaration)
        return protocols.map { proto in
            let ext: DeclSyntax
            if proto.trimmedDescription.hasSuffix("Hashable") {
                ext = """
                extension \(type.trimmed): Hashable {
                    \(raw: access)nonisolated static func == (lhs: \(type.trimmed), rhs: \(type.trimmed)) -> Bool { lhs === rhs }
                    \(raw: access)nonisolated func hash(into hasher: inout Hasher) { hasher.combine(ObjectIdentifier(self)) }
                }
                """
            } else {
                ext = "extension \(type.trimmed): \(raw: isolation)\(proto.trimmed) {}"
            }
            return ext.cast(ExtensionDeclSyntax.self)
        }
    }

    /// The members of an `@MainActor` class satisfy a protocol only on that actor.
    private static func conformanceIsolation(of declaration: some DeclGroupSyntax) -> String {
        let actor = declaration.attributes.compactMap { $0.as(AttributeSyntax.self)?.attributeName.trimmedDescription }
            .first { $0 == "MainActor" || $0 == "Swift.MainActor" }
        guard let actor else { return "" }
        #if compiler(>=6.2)
        return "@\(actor) "
        #else
        return "@preconcurrency "
        #endif
    }

    private static func accessModifier(of declaration: some DeclGroupSyntax) -> String {
        declaration.modifiers.contains { ["public", "open"].contains($0.name.text) } ? "public " : ""
    }
}

/// Reports every edit of a stored model property. The property stays a plain stored property.
public struct ModelPropertyMacro: AccessorMacro {
    public static func expansion(
        of attribute: AttributeSyntax,
        providingAccessorsOf declaration: some DeclSyntaxProtocol,
        in context: some MacroExpansionContext
    ) throws -> [AccessorDeclSyntax] {
        guard let variable = declaration.as(VariableDeclSyntax.self),
              let observer = StoredProperty.properties(of: variable).first?.observer else { return [] }
        return ["\(raw: observer) { _ModelEdits.record(self) }"]
    }
}

/// Marks a property that is not saved. `ModelMacro` looks for the attribute.
public struct TransientMacro: PeerMacro {
    public static func expansion(
        of attribute: AttributeSyntax,
        providingPeersOf declaration: some DeclSyntaxProtocol,
        in context: some MacroExpansionContext
    ) throws -> [DeclSyntax] {
        []
    }
}
