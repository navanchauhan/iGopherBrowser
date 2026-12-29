import CAdwaita
import Foundation
import OmniUICore
#if canImport(AppKit)
import AppKit
#endif

struct AdwaitaPresentation {
    var root: SemanticNode
    var modal: SemanticNode?
    var toolbar: AdwaitaHeaderToolbar
}

struct AdwaitaHeaderToolbar: Equatable {
    private static let segmentedStyleFlag: Int32 = 1 << 0
    private static let selectedStyleFlag: Int32 = 1 << 1

    var entry: AdwaitaHeaderEntry?
    var title: String?
    var actions: [Action] = []

    struct Action: Equatable {
        enum Placement: Int32 {
            case start = 0
            case end = 1
        }

        var label: String
        var actionID: Int
        var placement: Placement
        var isSegmented: Bool = false
        var isSelected: Bool = false
        var symbol: String?

        var styleFlags: Int32 {
            (isSegmented ? segmentedStyleFlag : 0) |
            (isSelected ? selectedStyleFlag : 0)
        }
    }

    mutating func merge(_ other: AdwaitaHeaderToolbar) {
        if entry == nil {
            entry = other.entry
        }
        if title == nil {
            title = other.title
        }
        actions.append(contentsOf: other.actions)
    }

    static func extractToolbarBar(from node: SemanticNode) -> AdwaitaHeaderToolbar? {
        guard case .stack(let axis, _) = node.kind, axis == .vertical else { return nil }
        guard node.children.count == 2, isDivider(node.children[1]) else { return nil }
        let row = node.children[0]
        guard case .stack(let rowAxis, _) = row.kind, rowAxis == .horizontal else { return nil }

        if let split = AdwaitaHeaderEntry.extract(from: row.children),
           looksLikeNavigationToolbar(entry: split.entry, nodes: row.children) {
            var toolbar = AdwaitaHeaderToolbar()
            toolbar.entry = split.entry
            let startActions = headerActions(in: Array(row.children[..<split.index]), placement: .start)
            let endActions = headerActions(in: Array(row.children[(split.index + 1)...]), placement: .end)
            toolbar.actions.append(contentsOf: startActions)
            toolbar.actions.append(contentsOf: endActions)
            return toolbar
        }

        let segments = toolbarSegments(in: row.children)
        guard !segments.isEmpty else { return nil }
        var toolbar = AdwaitaHeaderToolbar()
        for (index, segment) in segments.enumerated() {
            let placement: Action.Placement = index == 0 ? .start : .end
            let actions = headerActions(in: segment, placement: placement)
            if toolbar.title == nil {
                let title = textLabel(in: segment)
                if !title.isEmpty { toolbar.title = title }
            }
            toolbar.actions.append(contentsOf: actions)
        }
        return toolbar.title != nil || !toolbar.actions.isEmpty ? toolbar : nil
    }

    static func extractInlineToolbar(from node: SemanticNode) -> AdwaitaHeaderToolbar? {
        if case .modifier(.noOp("adwaita:omni-bottom-bar")) = node.kind { return nil }
        if let child = singleLayoutWrappedChild(in: node) {
            return extractInlineToolbar(from: child)
        }
        guard case .stack(let axis, _) = node.kind, axis == .horizontal else { return nil }
        guard let split = AdwaitaHeaderEntry.extract(from: node.children),
              looksLikeNavigationToolbar(entry: split.entry, nodes: node.children) else { return nil }

        var toolbar = AdwaitaHeaderToolbar()
        toolbar.entry = split.entry
        let startActions = headerActions(in: Array(node.children[..<split.index]), placement: .start)
        let endActions = headerActions(in: Array(node.children[(split.index + 1)...]), placement: .end)
        if startActions.isEmpty,
           endActions.isEmpty,
           !headerActions(in: [node.children[split.index]], placement: .end).isEmpty {
            return nil
        }
        toolbar.actions.append(contentsOf: startActions)
        toolbar.actions.append(contentsOf: endActions)
        return toolbar.entry != nil || !toolbar.actions.isEmpty ? toolbar : nil
    }

    private static func toolbarSegments(in children: [SemanticNode]) -> [[SemanticNode]] {
        var segments: [[SemanticNode]] = [[]]
        for child in children {
            if case .spacer = child.kind {
                if segments.last?.isEmpty == false {
                    segments.append([])
                }
            } else {
                segments[segments.count - 1].append(child)
            }
        }
        return segments.filter { !$0.isEmpty }
    }

    private static func singleLayoutWrappedChild(in node: SemanticNode) -> SemanticNode? {
        guard node.children.count == 1,
              case .modifier(let modifier) = node.kind else { return nil }
        switch modifier {
        case .padding, .frame, .background, .opacity, .offset, .accessibilityIdentifier,
             .accessibilityLabel, .accessibilityValue, .accessibilityHint, .help, .font,
             .foreground, .shadow, .glass, .crt, .noOp:
            return node.children[0]
        case .clip, .badge, .contextMenu, .dragSource:
            return nil
        }
    }

    private static func looksLikeNavigationToolbar(entry: AdwaitaHeaderEntry, nodes: [SemanticNode]) -> Bool {
        let entryText = "\(entry.placeholder) \(entry.text) \(entry.semanticHints.joined(separator: " "))".lowercased()
        let looksLikeURLField = entryText.contains("url") ||
            entryText.contains("gopher") ||
            entryText.contains("http") ||
            entryText.contains("address")
        guard looksLikeURLField else { return false }

        let labels = headerActions(in: nodes, placement: .end).map { $0.label.lowercased() }
        let navigationTerms = ["home", "back", "forward", "go", "share", "bookmark", "settings"]
        return labels.contains { label in
            navigationTerms.contains { label.contains($0) }
        }
    }

    private static func firstSymbol(in node: SemanticNode) -> String? {
        if case .image(let name) = node.kind { return name }
        for child in node.children {
            if let name = firstSymbol(in: child) { return name }
        }
        return nil
    }

    private static func headerActions(in nodes: [SemanticNode], placement: Action.Placement) -> [Action] {
        var actions: [Action] = []
        func visit(_ node: SemanticNode, labelOverride: String? = nil) {
            switch node.kind {
            case .segmentedControl(_, let selectedIndex):
                actions.append(contentsOf: segmentedActions(in: node, placement: placement, selectedIndex: selectedIndex))
            case .button(let actionID, _), .tapTarget(let actionID, _):
                let visualLabel = AdwaitaReconciliation.accessibilityText(in: node).trimmingCharacters(in: .whitespacesAndNewlines)
                let label = (labelOverride ?? AdwaitaReconciliation.accessibleLabel(for: node)).trimmingCharacters(in: .whitespacesAndNewlines)
                guard !isSuppressedSystemHeaderAction(label: label, visualLabel: visualLabel) else { return }
                guard !label.isEmpty, label != "Action", label != "☰" else { return }
                actions.append(Action(label: label, actionID: actionID, placement: placement, symbol: firstSymbol(in: node)))
            case .disabledButton:
                let visualLabel = AdwaitaReconciliation.accessibilityText(in: node).trimmingCharacters(in: .whitespacesAndNewlines)
                let label = (labelOverride ?? AdwaitaReconciliation.accessibleLabel(for: node)).trimmingCharacters(in: .whitespacesAndNewlines)
                guard !isSuppressedSystemHeaderAction(label: label, visualLabel: visualLabel) else { return }
                guard !label.isEmpty, label != "Action", label != "☰" else { return }
                actions.append(Action(label: label, actionID: 0, placement: placement, symbol: firstSymbol(in: node)))
            case .menu(let actionID, let title, let value, _):
                let label = labelOverride ?? (value.isEmpty ? title : value)
                guard !label.isEmpty else { return }
                actions.append(Action(label: label, actionID: actionID, placement: placement, symbol: label == "Menu" ? "ellipsis" : nil))
            case .disabledToggle, .disabledMenu, .disabledTextField:
                return
            case .modifier(.accessibilityIdentifier(let identifier)):
                let override = headerLabel(forAccessibilityIdentifier: identifier) ?? labelOverride
                for child in node.children {
                    visit(child, labelOverride: override)
                }
            case .modifier(.help(let help)):
                let override = help.trimmingCharacters(in: .whitespacesAndNewlines)
                for child in node.children {
                    visit(child, labelOverride: override.isEmpty ? labelOverride : override)
                }
            case .stack, .group, .zstack, .container, .modifier:
                for child in node.children {
                    visit(child, labelOverride: labelOverride)
                }
            default:
                return
            }
        }
        for node in nodes {
            visit(node)
        }
        return actions
    }

    private static func headerLabel(forAccessibilityIdentifier identifier: String) -> String? {
        switch identifier {
        case "home-button":
            return "Home"
        case "back-button":
            return "Back"
        case "forward-button":
            return "Forward"
        case "add-bookmark-button":
            return "Add Bookmark"
        case "bookmarks-history-button":
            return "Bookmarks"
        case "share-button":
            return "Share"
        case "settings-button":
            return "Settings"
        case "go-button":
            return "Go"
        default:
            return nil
        }
    }

    private static func isSuppressedSystemHeaderAction(label: String, visualLabel: String) -> Bool {
        visualLabel == "☰" && label == "Toggle Sidebar"
    }

    private static func segmentedActions(in node: SemanticNode, placement: Action.Placement, selectedIndex: Int) -> [Action] {
        var buttons: [(label: String, actionID: Int)] = []
        func collect(_ current: SemanticNode) {
            if case .button(let actionID, _) = current.kind {
                let label = AdwaitaReconciliation.accessibleLabel(for: current).trimmingCharacters(in: .whitespacesAndNewlines)
                if !label.isEmpty, label != "Action" {
                    buttons.append((label, actionID))
                }
                return
            }
            for child in current.children {
                collect(child)
            }
        }
        collect(node)
        return buttons.enumerated().map { index, button in
            Action(
                label: toolbarSegmentLabel(button.label),
                actionID: button.actionID,
                placement: placement,
                isSegmented: true,
                isSelected: index == selectedIndex
            )
        }
    }

    private static func toolbarSegmentLabel(_ label: String) -> String {
        label == "both" ? "\u{25EB}" : label
    }

    private static func textLabel(in nodes: [SemanticNode]) -> String {
        var parts: [String] = []
        func visit(_ node: SemanticNode) {
            switch node.kind {
            case .text(let text):
                let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
                if !trimmed.isEmpty {
                    parts.append(trimmed)
                }
            case .image, .webContent, .button, .tapTarget, .segmentedControl, .menu, .toggle, .textField, .textEditor:
                return
            case .stack, .group, .zstack, .container, .modifier:
                for child in node.children {
                    visit(child)
                }
            default:
                return
            }
        }
        for node in nodes {
            visit(node)
        }
        return parts.joined(separator: " ")
    }

    private static func isDivider(_ node: SemanticNode) -> Bool {
        if case .divider = node.kind {
            return true
        }
        return false
    }
}

struct AdwaitaHeaderEntry: Equatable {
    var placeholder: String
    var text: String
    var actionID: Int
    var semanticHints: [String]

    static func extract(from nodes: [SemanticNode]) -> (entry: AdwaitaHeaderEntry, index: Int)? {
        for (index, node) in nodes.enumerated() {
            if let entry = extract(from: node) {
                return (entry, index)
            }
        }
        return nil
    }

    static func extract(from node: SemanticNode) -> AdwaitaHeaderEntry? {
        switch node.kind {
        case .textField(let actionID, let placeholder, let text, _, _, let isSecure):
            guard !isSecure, actionID > 0 else { return nil }
            return AdwaitaHeaderEntry(
                placeholder: placeholder,
                text: text,
                actionID: actionID,
                semanticHints: semanticHints(in: node)
            )
        case .modifier:
            for child in node.children {
                if var entry = extract(from: child) {
                    entry.semanticHints.append(contentsOf: semanticHints(in: node))
                    return entry
                }
            }
            return nil
        case .stack, .group, .zstack, .container:
            for child in node.children {
                if let entry = extract(from: child) {
                    return entry
                }
            }
            return nil
        default:
            return nil
        }
    }

    private static func semanticHints(in node: SemanticNode) -> [String] {
        var hints: [String] = [node.id]
        if case .modifier(let modifier) = node.kind {
            switch modifier {
            case .accessibilityIdentifier(let value),
                 .accessibilityLabel(let value),
                 .help(let value),
                 .accessibilityHint(let value),
                 .accessibilityValue(let value):
                hints.append(value)
            default:
                break
            }
        }
        for child in node.children {
            hints.append(contentsOf: semanticHints(in: child))
        }
        return hints.filter { !$0.isEmpty }
    }
}

enum AdwaitaPresentationExtractor {
    static func extract(from root: SemanticNode) -> AdwaitaPresentation {
        var modal: SemanticNode?
        var toolbar = AdwaitaHeaderToolbar()
        let cleaned = stripPresentation(from: root, modal: &modal, toolbar: &toolbar)
        return AdwaitaPresentation(root: cleaned ?? SemanticNode(id: root.id, kind: .empty), modal: modal, toolbar: toolbar)
    }

    private static func stripPresentation(from node: SemanticNode, modal: inout SemanticNode?, toolbar: inout AdwaitaHeaderToolbar) -> SemanticNode? {
        if isAdwaitaDialog(node) {
            modal = nativeDialogContent(from: node)
            return nil
        }
        // An explicitly placed bottom bar belongs in the detail column.
        if case .modifier(.noOp("adwaita:omni-bottom-bar")) = node.kind { return node }
        if let toolbarBar = AdwaitaHeaderToolbar.extractToolbarBar(from: node) {
            toolbar.merge(toolbarBar)
            return nil
        }
        if let inlineToolbar = AdwaitaHeaderToolbar.extractInlineToolbar(from: node) {
            toolbar.merge(inlineToolbar)
            return nil
        }

        let children = node.children.compactMap { stripPresentation(from: $0, modal: &modal, toolbar: &toolbar) }
        if case .zstack = node.kind, children.count == 1 {
            return children[0]
        }
        return SemanticNode(id: node.id, kind: node.kind, children: children)
    }

    private static func isAdwaitaDialog(_ node: SemanticNode) -> Bool {
        if case .modifier(.background("adw-dialog")) = node.kind {
            return true
        }
        return false
    }

    private static func nativeDialogContent(from node: SemanticNode) -> SemanticNode {
        guard case .modifier(.background("adw-dialog")) = node.kind else {
            return node
        }
        let content = node.children.first(where: { $0.id.hasSuffix(".content") }) ?? node
        guard let stripped = presentationChromeContent(from: content) else {
            return content
        }
        if containsDismissButton(stripped) { return stripped }
        // Keep the generated Close button, but let the native sheet supply its
        // own themed surface instead of the terminal's fixed dark panel.
        if case .modifier(.background) = content.kind,
           content.children.count == 1, let chrome = content.children.first,
           containsDismissButton(chrome) {
            return chrome
        }
        return content
    }

    private static func presentationChromeContent(from node: SemanticNode) -> SemanticNode? {
        if case .scroll(axis: .vertical, _, _) = node.kind {
            return node.children.first
        }

        if case .stack(axis: .vertical, _) = node.kind,
           let scroll = node.children.first(where: isVerticalScroll) {
            return scroll.children.first ?? scroll
        }

        if isTransparentPresentationWrapper(node) {
            for child in node.children {
                if let content = presentationChromeContent(from: child) {
                    return content
                }
            }
        }

        return nil
    }

    private static func isVerticalScroll(_ node: SemanticNode) -> Bool {
        if case .scroll(axis: .vertical, _, _) = node.kind {
            return true
        }
        return false
    }

    private static func isTransparentPresentationWrapper(_ node: SemanticNode) -> Bool {
        switch node.kind {
        case .group, .zstack:
            return true
        case .modifier(let modifier):
            switch modifier {
            case .background, .frame, .padding, .clip, .shadow, .glass, .font, .opacity, .offset, .help, .noOp:
                return true
            default:
                return false
            }
        default:
            return false
        }
    }
}

func syncNativePresentation(_ modal: SemanticNode?, previous: SemanticNode?, focusedActionID: Int?, app: OpaquePointer?) {
    guard let app else { return }
    guard let modal else {
        omni_adw_app_dismiss_modal(app)
        return
    }
    if let previous {
        let changes = SemanticDiff.changes(from: previous, to: modal)
        if changes.isEmpty {
            return
        }
        if AdwaitaNodeBuilder.applyLeafUpdates(changes: changes, previous: previous, root: modal, app: app) {
            return
        }
        if AdwaitaNodeBuilder.applyStructuralReplacement(
            changes: changes,
            previous: previous,
            next: modal,
            focusedActionID: focusedActionID,
            app: app
        ) {
            return
        }
    }
    if shouldPresentModalInSettingsWindow(modal),
       let node = AdwaitaNodeBuilder.build(modal) {
        omni_adw_app_set_settings(app, node)
        omni_adw_app_present_settings(app)
        return
    }
    guard let node = AdwaitaNodeBuilder.build(modal) else {
        omni_adw_app_dismiss_modal(app)
        return
    }
    omni_adw_app_present_modal(app, node, "Presentation")
}

func shouldPresentModalInSettingsWindow(_ node: SemanticNode) -> Bool {
    containsFormContainer(node) && !containsDismissButton(node)
}

private func containsFormContainer(_ node: SemanticNode) -> Bool {
    if case .container(.form) = node.kind {
        return true
    }
    return node.children.contains(where: containsFormContainer)
}

private func containsDismissButton(_ node: SemanticNode) -> Bool {
    switch node.kind {
    case .button, .tapTarget:
        let label = adwaitaVisibleText(in: node).joined(separator: " ")
        if ["Cancel", "Close", "Done", "OK"].contains(where: { label.localizedCaseInsensitiveContains($0) }) {
            return true
        }
    default:
        break
    }
    return node.children.contains(where: containsDismissButton)
}

@MainActor
func appKitTransientPresentation(runtime: _UIRuntime, size: _Size) -> SemanticNode? {
    #if os(Linux)
    if let content = NSMenu.activeContentView {
        return runtime.semanticSnapshot(content, size: size).root
    }
    guard let content = NSPopover.activeContentView else { return nil }
    return runtime.semanticSnapshot(content, size: size).root
    #else
    _ = runtime
    _ = size
    return nil
    #endif
}

@MainActor
func combinedNativeHeaderActions(_ actions: [AdwaitaHeaderToolbar.Action]) -> [AdwaitaHeaderToolbar.Action] {
    var allActions = actions
    #if os(Linux)
    allActions.append(contentsOf: NSStatusBar.system.fallbackLabels.enumerated().map { index, label in
        AdwaitaHeaderToolbar.Action(label: label, actionID: adwaitaStatusItemActionOffset + index, placement: .end)
    })
    #endif
    return allActions
}

@MainActor
func syncNativeHeaderActions(_ allActions: [AdwaitaHeaderToolbar.Action], app: OpaquePointer?) {
    guard let app else { return }
    let labels = allActions.map(\.label)
    let symbols = allActions.map { $0.symbol ?? "" }
    let ids = allActions.map { Int32($0.actionID) }
    let placements = allActions.map { $0.placement.rawValue }
    let styles = allActions.map(\.styleFlags)
    labels.withCStringArray { labelPointers in
        symbols.withCStringArray { symbolPointers in
            omni_adw_app_set_header_actions_with_symbols(
                app, labelPointers, symbolPointers, ids, placements, styles, Int32(allActions.count)
            )
        }
    }
}

func syncNativeHeaderEntry(_ entry: AdwaitaHeaderEntry?, app: OpaquePointer?) {
    guard let app else { return }
    let placeholder = entry?.placeholder ?? ""
    let text = entry?.text ?? ""
    let actionID = Int32(entry?.actionID ?? 0)
    placeholder.withCString { placeholderPointer in
        text.withCString { textPointer in
            omni_adw_app_set_header_entry(app, placeholderPointer, textPointer, actionID)
        }
    }
}
