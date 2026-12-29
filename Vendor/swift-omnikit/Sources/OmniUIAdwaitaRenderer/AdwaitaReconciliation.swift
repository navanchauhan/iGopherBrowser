import Foundation
import OmniUICore

public struct AdwaitaNativeLeafUpdate: Sendable, Equatable {
    public enum Kind: Int32, Sendable, Equatable {
        case text = 0
        case button = 1
        case toggle = 2
        case textField = 3
        case textEditor = 4
        case dropdown = 5
        case progress = 6
        case slider = 7
        case stepper = 8
        case datePicker = 9
        case scroll = 10
        case colorPicker = 11
    }

    public let id: String
    public let kind: Kind
    public let text: String
    public let active: Bool

    public init(id: String, kind: Kind, text: String, active: Bool = false) {
        self.id = id
        self.kind = kind
        self.text = text
        self.active = active
    }
}

public struct AdwaitaNativeSubtreeReplacement: Sendable, Equatable {
    public let id: String
    public let node: SemanticNode

    public init(id: String, node: SemanticNode) {
        self.id = id
        self.node = node
    }

    public static func == (lhs: AdwaitaNativeSubtreeReplacement, rhs: AdwaitaNativeSubtreeReplacement) -> Bool {
        lhs.id == rhs.id &&
            lhs.node.id == rhs.node.id &&
            lhs.node.kind == rhs.node.kind &&
            lhs.node.children.map(\.id) == rhs.node.children.map(\.id)
    }
}

public enum AdwaitaReconciliation {
    public static func leafUpdates(changes: [SemanticChange], snapshot: SemanticSnapshot) -> [AdwaitaNativeLeafUpdate]? {
        leafUpdates(changes: changes, root: snapshot.root)
    }

    public static func leafUpdates(changes: [SemanticChange], root: SemanticNode) -> [AdwaitaNativeLeafUpdate]? {
        leafUpdates(changes: changes, previous: nil, root: root)
    }

    public static func leafUpdates(changes: [SemanticChange], previous: SemanticNode?, root: SemanticNode) -> [AdwaitaNativeLeafUpdate]? {
        guard changes.allSatisfy({ $0.kind == .updated }) else { return nil }
        let nodes = nodesByID(in: root)
        let oldNodes = previous.map { nodesByID(in: $0) }
        return leafUpdates(changes: changes, oldNodes: oldNodes, nodes: nodes)
    }

    public static func subtreeReplacement(changes: [SemanticChange], previous: SemanticNode, next: SemanticNode) -> AdwaitaNativeSubtreeReplacement? {
        guard !changes.isEmpty else { return nil }
        let previousNodes = nodesByID(in: previous)
        let nextNodes = nodesByID(in: next)
        if changes.allSatisfy({ $0.kind == .updated }),
           leafUpdates(changes: changes, oldNodes: previousNodes, nodes: nextNodes) != nil {
            return nil
        }

        let candidateIDs = Set(changes.compactMap { replacementCandidateID(for: $0) })
        guard let candidateID = replacementAncestor(in: candidateIDs, previousNodes: previousNodes, nextNodes: nextNodes) else { return nil }
        guard let nextNode = nextNodes[candidateID] else { return nil }
        return AdwaitaNativeSubtreeReplacement(id: candidateID, node: nextNode)
    }

    private static func leafUpdates(
        changes: [SemanticChange],
        oldNodes: [String: SemanticNode]?,
        nodes: [String: SemanticNode]
    ) -> [AdwaitaNativeLeafUpdate]? {
        var updates: [AdwaitaNativeLeafUpdate] = []
        updates.reserveCapacity(changes.count)
        for change in changes {
            guard let node = nodes[change.id], let update = nativeLeafUpdate(for: node) else { return nil }
            if let oldNodes {
                guard let old = oldNodes[change.id], canReuseWidget(from: old.kind, to: node.kind) else { return nil }
            }
            updates.append(update)
        }
        return updates
    }

    private static func replacementAncestor(
        in candidateIDs: Set<String>,
        previousNodes: [String: SemanticNode],
        nextNodes: [String: SemanticNode]
    ) -> String? {
        let existingCandidates = candidateIDs.filter { previousNodes[$0] != nil && nextNodes[$0] != nil }
        let sorted = existingCandidates.sorted { lhs, rhs in
            if lhs.count == rhs.count { return lhs < rhs }
            return lhs.count < rhs.count
        }
        return sorted.first { candidate in
            candidateIDs.allSatisfy { id in
                id == candidate || id.hasPrefix(candidate + ".")
            }
        }
    }

    private static func replacementCandidateID(for change: SemanticChange) -> String? {
        switch change.kind {
        case .childrenReordered:
            return change.id
        case .updated:
            return change.id
        case .inserted, .removed:
            return parentID(of: change.id)
        }
    }

    private static func parentID(of id: String) -> String? {
        if let dot = id.lastIndex(of: ".") {
            let parent = String(id[..<dot])
            return parent.isEmpty ? nil : parent
        }
        return nil
    }

    private static func nodesByID(in root: SemanticNode) -> [String: SemanticNode] {
        var nodes: [String: SemanticNode] = [:]
        func visit(_ node: SemanticNode) {
            nodes[node.id] = node
            for child in node.children {
                visit(child)
            }
        }
        visit(root)
        return nodes
    }

    // The native leaf setter only updates values. Signal handlers, input masking,
    // ranges and other constructor arguments stay attached to the existing widget.
    private static func canReuseWidget(from old: SemanticNode.Kind, to new: SemanticNode.Kind) -> Bool {
        switch (old, new) {
        case (.text, .text), (.progress, .progress):
            return true
        case (.button(let a, _), .button(let b, _)),
             (.toggle(let a, _, _), .toggle(let b, _, _)),
             (.textEditor(let a, _, _, _), .textEditor(let b, _, _, _)):
            return a == b
        case (.textField(let a, let prompt, _, _, _, let secure), .textField(let b, let newPrompt, _, _, _, let newSecure)):
            return a == b && prompt == newPrompt && secure == newSecure
        case (.menu(let a, let title, _, _), .menu(let b, let newTitle, _, _)):
            return a == b && title == newTitle
        case (.scroll(let axis, let a, _), .scroll(let newAxis, let b, _)):
            return a == b && axis == newAxis
        case (.slider(_, _, let lo, let hi, let step, let set, let dec, let inc),
              .slider(_, _, let newLo, let newHi, let newStep, let newSet, let newDec, let newInc)):
            return (lo, hi, step, set, dec, inc) == (newLo, newHi, newStep, newSet, newDec, newInc)
        case (.stepper(_, _, let dec, let inc), .stepper(_, _, let newDec, let newInc)):
            return (dec, inc) == (newDec, newInc)
        case (.datePicker(_, _, _, let set, let dec, let inc), .datePicker(_, _, _, let newSet, let newDec, let newInc)):
            return (set, dec, inc) == (newSet, newDec, newInc)
        case (.colorPicker(_, _, let opacity, let set), .colorPicker(_, _, let newOpacity, let newSet)):
            return (opacity, set) == (newOpacity, newSet)
        default:
            return false
        }
    }

    private static func nativeLeafUpdate(for node: SemanticNode) -> AdwaitaNativeLeafUpdate? {
        switch node.kind {
        case .text(let text):
            return AdwaitaNativeLeafUpdate(id: node.id, kind: .text, text: text)
        case .image(let text):
            if _OmniWebViewRegistry.payload(for: text) != nil {
                return nil
            }
            return AdwaitaNativeLeafUpdate(id: node.id, kind: .text, text: _terminalSymbolString(text))
        case .webContent:
            return nil
        case .button, .tapTarget:
            return AdwaitaNativeLeafUpdate(id: node.id, kind: .button, text: accessibleLabel(for: node))
        case .toggle(_, _, let isOn):
            return AdwaitaNativeLeafUpdate(id: node.id, kind: .toggle, text: accessibleLabel(for: node), active: isOn)
        case .textField(_, _, let text, _, _, _):
            return AdwaitaNativeLeafUpdate(id: node.id, kind: .textField, text: text)
        case .textEditor(_, let text, _, _):
            return AdwaitaNativeLeafUpdate(id: node.id, kind: .textEditor, text: text)
        case .menu(_, let title, let value, _):
            if menuItems(in: node).isEmpty {
                return AdwaitaNativeLeafUpdate(id: node.id, kind: .button, text: value.isEmpty ? title : "\(title): \(value)")
            }
            return AdwaitaNativeLeafUpdate(id: node.id, kind: .dropdown, text: value)
        case .progress(let label, let fraction):
            return AdwaitaNativeLeafUpdate(id: node.id, kind: .progress, text: progressUpdateText(label: label, fraction: fraction))
        case .slider(let label, let value, _, _, _, _, _, _):
            return AdwaitaNativeLeafUpdate(id: node.id, kind: .slider, text: "\(value)\n\(label)")
        case .stepper(let label, let value, _, _):
            return AdwaitaNativeLeafUpdate(id: node.id, kind: .stepper, text: "\(value ?? 0)\n\(label)")
        case .datePicker(let label, let value, let timestamp, _, _, _):
            return AdwaitaNativeLeafUpdate(id: node.id, kind: .datePicker, text: "\(timestamp)\n\(value)\n\(label)")
        case .colorPicker(let label, let value, _, _):
            return AdwaitaNativeLeafUpdate(id: node.id, kind: .colorPicker, text: "\(value)\n\(label)")
        case .segmentedControl:
            return nil
        case .scroll(_, _, let offset):
            return AdwaitaNativeLeafUpdate(id: node.id, kind: .scroll, text: "\(offset)")
        default:
            return nil
        }
    }

    static func accessibleLabel(for node: SemanticNode) -> String {
        if let label = explicitAccessibilityLabel(in: node) {
            return label
        }
        if case .disabledButton(let label) = node.kind, !label.isEmpty {
            return label
        }
        if case .disabledToggle(let label, _) = node.kind, !label.isEmpty {
            return label
        }
        if case .text(let text) = node.kind, !text.isEmpty {
            return text
        }
        if case .image(let text) = node.kind {
            if let payload = _OmniWebViewRegistry.payload(for: text) {
                return payload.url.absoluteString
            }
            return _terminalSymbolString(text)
        }
        if case .webContent(_, _, let url, let label, let description) = node.kind {
            return label ?? description ?? url
        }
        let collected = accessibilityText(in: node)
        if let helpLabel = explicitHelpLabel(in: node), shouldPreferHelpLabel(over: collected) {
            return helpLabel
        }
        if !collected.isEmpty {
            return collected
        }
        // Empty checkboxes rely on the surrounding row or accessibility modifier.
        // Rendering a synthetic caption adds an unrelated word beside every file.
        if case .toggle = node.kind { return "" }
        return "Action"
    }

    static func accessibilityText(in node: SemanticNode) -> String {
        var parts: [String] = []
        collectAccessibilityText(in: node, into: &parts)
        return parts
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .joined(separator: " ")
    }

    private static func collectAccessibilityText(in node: SemanticNode, into parts: inout [String]) {
        switch node.kind {
        case .text(let text):
            parts.append(text)
        case .image(let text):
            if let payload = _OmniWebViewRegistry.payload(for: text) {
                parts.append(payload.url.absoluteString)
            } else {
                parts.append(_terminalSymbolString(text))
            }
        case .webContent(_, _, let url, let label, let description):
            parts.append(label ?? url)
            if let description {
                parts.append(description)
            }
        case .disabledButton(let label), .disabledTextField(_, let label, _):
            parts.append(label)
        case .disabledToggle(let label, _), .disabledMenu(let label, _):
            parts.append(label)
        case .spacer, .empty, .divider, .drawingIsland:
            break
        default:
            break
        }
        for child in node.children {
            collectAccessibilityText(in: child, into: &parts)
        }
    }

    private static func explicitAccessibilityLabel(in node: SemanticNode) -> String? {
        if case .modifier(.accessibilityLabel(let label)) = node.kind, !label.isEmpty {
            return label
        }
        for child in node.children {
            if let label = explicitAccessibilityLabel(in: child) {
                return label
            }
        }
        return nil
    }

    private static func explicitHelpLabel(in node: SemanticNode) -> String? {
        if case .modifier(.help(let label)) = node.kind, !label.isEmpty {
            return label
        }
        for child in node.children {
            if let label = explicitHelpLabel(in: child) {
                return label
            }
        }
        return nil
    }

    private static func shouldPreferHelpLabel(over label: String) -> Bool {
        let trimmed = label.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty || trimmed == "Action" {
            return true
        }
        let symbolicLabels: Set<String> = [
            "⌂", "‹", "›", "↻", "☰", "⚙", "📄", "≣", "↗", "◆", "◇", "🌐", "◫", "⊘", "👁", "⚠", "+", "⌕", "🔍", "✓"
        ]
        return symbolicLabels.contains(trimmed)
    }

    static func menuItems(in node: SemanticNode) -> [(label: String, actionID: Int)] {
        node.children.compactMap { child in
            let actionID: Int
            switch child.kind {
            case .button(let id, _), .tapTarget(let id, _):
                actionID = id
            default:
                return nil
            }
            return (accessibleLabel(for: child), actionID)
        }
    }

    static func segmentedItems(in node: SemanticNode) -> [(label: String, actionID: Int)] {
        var items: [(label: String, actionID: Int)] = []
        func collect(_ current: SemanticNode) {
            if case .button(let actionID, _) = current.kind {
                let label = accessibleLabel(for: current).trimmingCharacters(in: .whitespacesAndNewlines)
                if !label.isEmpty, label != "Action" {
                    items.append((label, actionID))
                }
                return
            }
            if case .tapTarget(let actionID, _) = current.kind {
                let label = accessibleLabel(for: current).trimmingCharacters(in: .whitespacesAndNewlines)
                if !label.isEmpty, label != "Action" {
                    items.append((label, actionID))
                }
                return
            }
            for child in current.children {
                collect(child)
            }
        }
        collect(node)
        return items
    }

    static func progressUpdateText(label: String, fraction: Double?) -> String {
        let clamped = max(0, min(1, fraction ?? 0))
        let prefix = label.isEmpty ? "Progress" : label
        let display = fraction.map { "\(prefix) \(Int((max(0, min(1, $0)) * 100).rounded()))%" } ?? prefix
        return "\(clamped)\n\(display)"
    }
}
