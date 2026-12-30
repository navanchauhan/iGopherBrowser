import SwiftSyntax
import SwiftSyntaxBuilder
import SwiftSyntaxMacros

/// Stub implementation for SwiftData's `@Model` macro.
///
/// The real SwiftData macro synthesizes persistence + observation metadata. For OmniKit's
/// compatibility layer, we only need the attribute to be recognized by the compiler.
public struct ModelMacro: MemberMacro, ExtensionMacro {
    public static func expansion(
        of attribute: AttributeSyntax,
        providingMembersOf declaration: some DeclGroupSyntax,
        conformingTo protocols: [TypeSyntax],
        in context: some MacroExpansionContext
    ) throws -> [DeclSyntax] {
        []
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
        let access = declaration.modifiers.contains { ["public", "open"].contains($0.name.text) } ? "public " : ""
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
                ext = "extension \(type.trimmed): \(proto.trimmed) {}"
            }
            return ext.cast(ExtensionDeclSyntax.self)
        }
    }
}
