import CAdwaita
import Foundation
import OmniUICore
#if canImport(AppKit)
import AppKit
#endif

enum AdwaitaNodeBuilder {
    private enum BuildContext: Equatable {
        case normal
        case sidebar
        case horizontal
        case inline
        case settings
    }

    static func offsetActionIDs(in node: SemanticNode, by offset: Int) -> SemanticNode {
        let kind: SemanticNode.Kind
        switch node.kind {
        case .scroll(let axis, let actionID, let offsetValue):
            kind = .scroll(axis: axis, actionID: actionID + offset, offset: offsetValue)
        case .button(let actionID, let isFocused):
            kind = .button(actionID: actionID + offset, isFocused: isFocused)
        case .tapTarget(let actionID, let tapCount):
            kind = .tapTarget(actionID: actionID + offset, tapCount: tapCount)
        case .toggle(let actionID, let isFocused, let isOn):
            kind = .toggle(actionID: actionID + offset, isFocused: isFocused, isOn: isOn)
        case .textField(let actionID, let placeholder, let text, let cursor, let isFocused, let isSecure):
            kind = .textField(actionID: actionID + offset, placeholder: placeholder, text: text, cursor: cursor, isFocused: isFocused, isSecure: isSecure)
        case .textEditor(let actionID, let text, let cursor, let isFocused):
            kind = .textEditor(actionID: actionID + offset, text: text, cursor: cursor, isFocused: isFocused)
        case .menu(let actionID, let title, let value, let isExpanded):
            kind = .menu(actionID: actionID + offset, title: title, value: value, isExpanded: isExpanded)
        case .slider(let label, let value, let lowerBound, let upperBound, let step, let setActionID, let decrementActionID, let incrementActionID):
            kind = .slider(
                label: label,
                value: value,
                lowerBound: lowerBound,
                upperBound: upperBound,
                step: step,
                setActionID: setActionID.map { $0 + offset },
                decrementActionID: decrementActionID.map { $0 + offset },
                incrementActionID: incrementActionID.map { $0 + offset }
            )
        case .stepper(let label, let value, let decrementActionID, let incrementActionID):
            kind = .stepper(
                label: label,
                value: value,
                decrementActionID: decrementActionID.map { $0 + offset },
                incrementActionID: incrementActionID.map { $0 + offset }
            )
        case .datePicker(let label, let value, let timestamp, let setActionID, let decrementActionID, let incrementActionID):
            kind = .datePicker(
                label: label,
                value: value,
                timestamp: timestamp,
                setActionID: setActionID.map { $0 + offset },
                decrementActionID: decrementActionID.map { $0 + offset },
                incrementActionID: incrementActionID.map { $0 + offset }
            )
        case .segmentedControl:
            kind = node.kind
        case .colorPicker(let label, let value, let supportsOpacity, let setActionID):
            kind = .colorPicker(
                label: label,
                value: value,
                supportsOpacity: supportsOpacity,
                setActionID: setActionID.map { $0 + offset }
            )
        case .disclosureGroup(let label, let isExpanded, let toggleActionID):
            kind = .disclosureGroup(
                label: label,
                isExpanded: isExpanded,
                toggleActionID: toggleActionID.map { $0 + offset }
            )
        case .modifier(.contextMenu(let items)):
            kind = .modifier(.contextMenu(items: items.map {
                SemanticContextMenuItem(label: $0.label, actionID: $0.actionID + offset)
            }))
        default:
            kind = node.kind
        }
        return SemanticNode(
            id: node.id,
            kind: kind,
            children: node.children.map { offsetActionIDs(in: $0, by: offset) }
        )
    }

    private nonisolated(unsafe) static var dynamicColorClassCache: [String: String] = [:]
    private nonisolated(unsafe) static var dynamicGradientClassCache: [String: String] = [:]
    private nonisolated(unsafe) static var dynamicShadowClassCache: [String: String] = [:]
    private nonisolated(unsafe) static var dynamicScanlineClassCache: [String: String] = [:]
    private static let diffTraceEnabled = ProcessInfo.processInfo.environment["OMNIUI_ADWAITA_DIFF_TRACE"] == "1"

    static func containsTextAction(_ targetActionID: Int, in node: SemanticNode) -> Bool {
        switch node.kind {
        case .textField(let actionID, _, _, _, _, _), .textEditor(let actionID, _, _, _):
            if actionID == targetActionID { return true }
        default:
            break
        }
        for child in node.children {
            if containsTextAction(targetActionID, in: child) { return true }
        }
        return false
    }

    static func textValues(in node: SemanticNode) -> [Int: String] {
        var values: [Int: String] = [:]
        collectTextValues(in: node, into: &values)
        return values
    }

    private nonisolated(unsafe) static var activeVerticalExpandCache: [String: Bool]?

    static func build(_ node: SemanticNode) -> OpaquePointer? {
        omni_adw_begin_css_batch()
        let previousCache = activeVerticalExpandCache
        activeVerticalExpandCache = [:]
        defer {
            activeVerticalExpandCache = previousCache
            omni_adw_end_css_batch()
        }
        return build(node, context: .normal)
    }

    private static func build(_ node: SemanticNode, context: BuildContext) -> OpaquePointer? {
        let built: OpaquePointer?
        var metadataID = node.id
        switch node.kind {
        case .empty:
            built = omni_adw_box_new(1, 0)
        case .group:
            if let css = crtScanlineOverlayCSSClass(from: node.children) {
                built = omni_adw_frame_new(css, 0)
                if let built {
                    omni_adw_node_set_expand(built, 1, 1)
                }
            } else {
                built = container(vertical: true, spacing: 6, children: node.children, context: context)
            }
        case .zstack(let alignment):
            built = overlay(children: node.children, alignment: alignment, context: context)
        case .spacer:
            built = omni_adw_box_new(1, 0)
        case .stack(let axis, let spacing):
            built = container(vertical: axis == .vertical, spacing: Int32(spacing), children: node.children, context: context)
        case .flowLayout(let horizontalSpacing, let verticalSpacing):
            built = flowContainer(horizontalSpacing: Int32(horizontalSpacing), verticalSpacing: Int32(verticalSpacing), children: node.children, context: context)
        case .text(let text):
            built = omni_adw_text_new(text)
            applyInlineTextLayout(to: built, context: context)
        case .image(let text):
            if let payload = _OmniWebViewRegistry.payload(for: text) {
                built = webViewNode(for: payload)
            } else if let data = _OmniImageRegistry.data(for: text) {
                built = data.withUnsafeBytes { bytes in
                    omni_adw_image_new(bytes.bindMemory(to: UInt8.self).baseAddress, Int32(data.count), "Story image")
                }
            } else {
                let fallback = _terminalSymbolString(text)
                built = omni_adw_symbol_image_new(text, fallback, fallback)
                applyInlineTextLayout(to: built, context: context)
            }
        case .webContent(let registryKey, _, _, _, _):
            if let payload = _OmniWebViewRegistry.payload(for: registryKey) {
                built = webViewNode(for: payload)
            } else {
                built = omni_adw_text_new(accessibleLabel(for: node))
            }
        case .button(let actionID, _):
            let label = accessibleLabel(for: node)
            if rendersAsInlineButton(node, context: context) {
                built = omni_adw_inline_button_new(label, Int32(actionID), foregroundCSSClass(in: node) ?? "")
            } else if rendersComplexButtonContent(node) {
                built = omni_adw_click_container_new(label, Int32(actionID))
            } else {
                built = omni_adw_button_new(label, Int32(actionID))
            }
            if let built, rendersComplexButtonContent(node), let child = node.children.first, let childNode = build(child, context: .inline) {
                if shouldExpandVertically(child) {
                    omni_adw_node_set_expand(childNode, -1, 1)
                }
                omni_adw_node_append(built, childNode)
            }
        case .tapTarget(let actionID, let tapCount):
            if let switchRow = switchStyledRow(in: node) {
                built = context == .settings
                    ? omni_adw_switch_row_new(switchRow.title, switchRow.isOn ? 1 : 0, Int32(switchRow.actionID))
                    : omni_adw_toggle_new(switchRow.title, switchRow.isOn ? 1 : 0, Int32(switchRow.actionID))
            } else {
                let label = accessibleLabel(for: node)
                if rendersAsInlineButton(node, context: context) {
                    built = omni_adw_inline_button_new(label, Int32(actionID), foregroundCSSClass(in: node) ?? "")
                } else if rendersComplexButtonContent(node) {
                    built = omni_adw_click_container_new(label, Int32(actionID))
                } else {
                    built = omni_adw_button_new(label, Int32(actionID))
                }
                if let built {
                    omni_adw_node_set_required_click_count(built, Int32(max(1, tapCount)))
                }
                if let built, rendersComplexButtonContent(node), let child = node.children.first, let childNode = build(child, context: .inline) {
                    if shouldExpandVertically(child) {
                        omni_adw_node_set_expand(childNode, -1, 1)
                    }
                    omni_adw_node_append(built, childNode)
                }
            }
        case .toggle(let actionID, _, let isOn):
            if context == .settings {
                built = omni_adw_switch_row_new(accessibleLabel(for: node), isOn ? 1 : 0, Int32(actionID))
            } else {
                built = omni_adw_toggle_new(accessibleLabel(for: node), isOn ? 1 : 0, Int32(actionID))
            }
        case .textField(let actionID, let placeholder, let text, _, _, let isSecure):
            built = isSecure
                ? omni_adw_secure_entry_new(placeholder, text, Int32(actionID))
                : omni_adw_entry_new(placeholder, text, Int32(actionID))
        case .textEditor(let actionID, let text, _, _):
            built = omni_adw_text_view_new(text, Int32(actionID))
        case .menu(let actionID, let title, let value, let isExpanded):
            let items = menuItems(in: node)
            if items.isEmpty {
                built = omni_adw_button_new(value.isEmpty ? title : "\(title): \(value)", Int32(actionID))
            } else {
                var ids = items.map { Int32($0.actionID) }
                built = items.map(\.label).withCStringArray { labels in
                    ids.withUnsafeMutableBufferPointer { idBuffer in
                        omni_adw_dropdown_new(title, value, labels, idBuffer.baseAddress, Int32(items.count), isExpanded ? 1 : 0)
                    }
                }
            }
        case .disabledButton(let label):
            let resolvedLabel = disabledButtonLabel(label, children: node.children)
            built = omni_adw_button_new(resolvedLabel, 0)
            if let built {
                omni_adw_node_set_sensitive(built, 0)
            }
        case .disabledToggle(let label, let isOn):
            built = context == .settings
                ? omni_adw_switch_row_new(label, isOn ? 1 : 0, 0)
                : omni_adw_toggle_new(label, isOn ? 1 : 0, 0)
            if let built {
                omni_adw_node_set_sensitive(built, 0)
            }
        case .disabledTextField(let placeholder, let text, let isSecure):
            built = isSecure
                ? omni_adw_secure_entry_new(placeholder, text, 0)
                : omni_adw_entry_new(placeholder, text, 0)
            if let built {
                omni_adw_node_set_sensitive(built, 0)
            }
        case .disabledMenu(let title, let value):
            built = omni_adw_button_new(value.isEmpty ? title : "\(title): \(value)", 0)
            if let built {
                omni_adw_node_set_sensitive(built, 0)
            }
        case .progress(let label, let fraction):
            built = omni_adw_progress_new(progressLabel(label: label, fraction: fraction), max(0, min(1, fraction ?? 0)))
        case .slider(let label, let value, let lowerBound, let upperBound, let step, let setActionID, let decrementActionID, let incrementActionID):
            guard let parent = omni_adw_box_new(1, 4) else { return nil }
            if let scale = omni_adw_scale_new(label.isEmpty ? "Slider" : label, value, lowerBound, upperBound, step ?? 0, Int32(setActionID ?? 0), Int32(decrementActionID ?? 0), Int32(incrementActionID ?? 0)) {
                omni_adw_node_set_metadata(scale, node.id, label.isEmpty ? "Slider" : label)
                omni_adw_node_append(parent, scale)
            }
            built = parent
            metadataID = "\(node.id).container"
        case .stepper(let label, let value, let decrementActionID, let incrementActionID):
            guard let parent = omni_adw_box_new(1, 4) else { return nil }
            if let spin = omni_adw_spin_new(label.isEmpty ? "Stepper" : label, value ?? 0, Int32(decrementActionID ?? 0), Int32(incrementActionID ?? 0)) {
                omni_adw_node_set_metadata(spin, node.id, label.isEmpty ? "Stepper" : label)
                omni_adw_node_append(parent, spin)
            }
            built = parent
            metadataID = "\(node.id).container"
        case .datePicker(let label, let value, let timestamp, let setActionID, let decrementActionID, let incrementActionID):
            guard let parent = omni_adw_box_new(1, 4) else { return nil }
            if let date = omni_adw_date_new(label.isEmpty ? "Date" : label, value, timestamp, Int32(setActionID ?? 0), Int32(decrementActionID ?? 0), Int32(incrementActionID ?? 0)) {
                omni_adw_node_set_metadata(date, node.id, label.isEmpty ? "Date" : label)
                omni_adw_node_append(parent, date)
            }
            built = parent
            metadataID = "\(node.id).container"
        case .segmentedControl(let title, let selectedIndex):
            let items = AdwaitaReconciliation.segmentedItems(in: node)
            if items.isEmpty {
                built = container(vertical: false, spacing: 0, children: node.children, context: context)
            } else {
                var ids = items.map { Int32($0.actionID) }
                built = items.map(\.label).withCStringArray { labels in
                    ids.withUnsafeMutableBufferPointer { idBuffer in
                        omni_adw_segmented_new(title, labels, idBuffer.baseAddress, Int32(selectedIndex), Int32(items.count))
                    }
                }
            }
        case .colorPicker(let label, let value, let supportsOpacity, let setActionID):
            built = omni_adw_color_button_new(label.isEmpty ? "Color" : label, value, supportsOpacity ? 1 : 0, Int32(setActionID ?? 0))
        case .labeledContent(let label, let value):
            built = omni_adw_action_row_new(label, value)
        case .disclosureGroup(let label, let isExpanded, let toggleActionID):
            guard let expander = omni_adw_expander_new(label.isEmpty ? "Details" : label, isExpanded ? 1 : 0, Int32(toggleActionID ?? 0)) else { return nil }
            for child in node.children {
                if let builtChild = build(child, context: context) {
                    omni_adw_node_append(expander, builtChild)
                }
            }
            built = expander
        case .groupBox(let label):
            guard let group = omni_adw_preferences_group_new(label, "") else { return nil }
            for child in node.children {
                if let builtChild = buildSettingsRow(child, context: .settings) {
                    omni_adw_node_append(group, builtChild)
                }
            }
            built = group
        case .contentUnavailable(let title, let description):
            guard let status = omni_adw_status_page_new(title, description ?? "") else { return nil }
            if !node.children.isEmpty,
               let actions = container(vertical: false, spacing: 8, children: node.children, context: context) {
                omni_adw_node_append(status, actions)
            }
            built = status
        case .section(let header, let footer):
            guard let group = omni_adw_preferences_group_new(header, footer) else { return nil }
            for child in node.children {
                if let builtChild = buildSettingsRow(child, context: .settings) {
                    omni_adw_node_append(group, builtChild)
                }
            }
            built = group
        case .scroll(let axis, _, let offset):
            guard let scroll = omni_adw_scroll_new(axis == .vertical ? 1 : 0, Double(offset)) else { return nil }
            if let child = container(vertical: true, spacing: 6, children: node.children, context: context) {
                omni_adw_node_append(scroll, child)
            }
            built = scroll
        case .divider:
            built = omni_adw_separator_new()
        case .drawingIsland(let kind):
            switch kind {
            case .shape(let name, let fill, _):
                built = omni_adw_drawing_new("OmniUI shape(\(name))", fill)
            case .gradient(let colors, let startX, let startY, let endX, let endY):
                built = colors.withCStringArray { colorPointers in
                    omni_adw_gradient_new(
                        "OmniUI gradient",
                        colorPointers,
                        Int32(colors.count),
                        startX,
                        startY,
                        endX,
                        endY
                    )
                }
            case .canvas:
                built = omni_adw_drawing_new("OmniUI canvas", nil)
            }
        case .container(let role):
            built = semanticContainer(role, children: node.children, context: context)
        case .modifier(let modifier):
            if case .accessibilityIdentifier(let identifier) = modifier, !identifier.isEmpty {
                metadataID = identifier
            }
            built = modifiedContainer(modifier, children: node.children, context: context)
        }
        if let built {
            switch node.kind {
            case .button, .tapTarget, .disabledButton:
                applySymbolicButtonLabel(node, to: built)
                if hasRootFlexibleHorizontalFrame(node) {
                    omni_adw_node_set_expand(built, 1, -1)
                }
            default: break
            }
            omni_adw_node_set_metadata(built, metadataID, metadataLabel(for: node))
        }
        return built
    }

    static func applyLeafUpdates(changes: [SemanticChange], previous: SemanticNode, root: SemanticNode, app: OpaquePointer?) -> Bool {
        guard let app else { return false }
        guard let updates = AdwaitaReconciliation.leafUpdates(changes: changes, previous: previous, root: root) else { return false }
        let traceDiff = diffTraceEnabled
        for update in updates {
            let applied = omni_adw_app_update_node(app, update.id, update.kind.rawValue, update.text, update.active ? 1 : 0)
            if traceDiff {
                print("OmniUI Adwaita leaf update: id=\(update.id) kind=\(update.kind.rawValue) bytes=\(update.text.utf8.count) applied=\(applied)")
            }
            if applied == 0 {
                return false
            }
        }
        return true
    }

    static func applyStructuralReplacement(
        changes: [SemanticChange],
        previous: SemanticNode,
        next: SemanticNode,
        focusedActionID: Int?,
        app: OpaquePointer?
    ) -> Bool {
        guard let app else { return false }
        guard
            let replacement = AdwaitaReconciliation.subtreeReplacement(changes: changes, previous: previous, next: next),
            let node = build(replacement.node)
        else { return false }
        return omni_adw_app_replace_node(app, replacement.id, node, Int32(focusedActionID ?? 0)) != 0
    }

    private static func collectTextValues(in node: SemanticNode, into values: inout [Int: String]) {
        if case .textField(let actionID, _, let text, _, _, _) = node.kind {
            values[actionID] = text
        }
        if case .textEditor(let actionID, let text, _, _) = node.kind {
            values[actionID] = text
        }
        for child in node.children {
            collectTextValues(in: child, into: &values)
        }
    }

    private static func menuItems(in node: SemanticNode) -> [(label: String, actionID: Int)] {
        AdwaitaReconciliation.menuItems(in: node)
    }

    private static func container(vertical: Bool, spacing: Int32, children: [SemanticNode], context: BuildContext) -> OpaquePointer? {
        guard let parent = omni_adw_box_new(vertical ? 1 : 0, spacing) else { return nil }
        let homogeneousHorizontal = !vertical && shouldUseHomogeneousHorizontalBox(children)
        if homogeneousHorizontal {
            omni_adw_box_set_homogeneous(parent, 1)
        }
        var anyChildExpandsVertically = false
        for child in children {
            let built: OpaquePointer?
            if case .spacer = child.kind {
                built = omni_adw_box_new(vertical ? 1 : 0, 0)
                if let built {
                    omni_adw_node_set_expand(built, 1, vertical ? 1 : 0)
                }
            } else {
                built = build(child, context: childContext(forContainerVertical: vertical, parent: context))
            }
            let childExpandsVertically = shouldExpandVertically(child)
            if childExpandsVertically {
                anyChildExpandsVertically = true
            }
            if let built {
                if homogeneousHorizontal, !isZeroWidthFrame(child) {
                    omni_adw_node_set_expand(built, 1, -1)
                }
                if childExpandsVertically {
                    omni_adw_node_set_expand(built, -1, 1)
                }
                omni_adw_node_append(parent, built)
            }
        }
        if anyChildExpandsVertically {
            omni_adw_node_set_expand(parent, -1, 1)
        }
        return parent
    }

    private static func childContext(forContainerVertical vertical: Bool, parent: BuildContext) -> BuildContext {
        if parent == .inline || parent == .settings { return parent }
        if vertical { return parent == .horizontal ? .normal : parent }
        return .horizontal
    }

    private static func applyInlineTextLayout(to node: OpaquePointer?, context: BuildContext) {
        guard let node, context == .horizontal || context == .inline else { return }
        omni_adw_node_set_expand(node, 0, -1)
        omni_adw_node_set_text_wrap(node, 0)
    }

    private static func flowContainer(horizontalSpacing: Int32, verticalSpacing: Int32, children: [SemanticNode], context: BuildContext) -> OpaquePointer? {
        guard let parent = omni_adw_flow_new(horizontalSpacing, verticalSpacing) else { return nil }
        for child in children {
            if let built = build(child, context: context) {
                omni_adw_node_append(parent, built)
            }
        }
        if children.contains(where: shouldExpandVertically) {
            omni_adw_node_set_expand(parent, -1, 1)
        }
        return parent
    }

    private static func overlay(children: [SemanticNode], alignment: String, context: BuildContext) -> OpaquePointer? {
        let renderChildren = overlayRenderableChildren(children)
        if renderChildren.count == 1, let child = renderChildren.first {
            return build(child, context: context)
        }
        guard let parent = omni_adw_overlay_new() else { return nil }
        if context == .horizontal || context == .inline {
            omni_adw_node_set_expand(parent, renderChildren.contains(where: hasFlexibleHorizontalFrame) ? 1 : 0, 0)
        }
        var index = 0
        while index < renderChildren.count {
            if let run = crtScanlineOverlayRun(in: renderChildren, startingAt: index),
               let scanlines = omni_adw_frame_new(run.css, 0) {
                omni_adw_node_set_expand(scanlines, 1, 1)
                omni_adw_node_append_overlay(parent, scanlines, alignment)
                index += run.count
                continue
            }
            let child = renderChildren[index]
            if let built = build(child, context: context) {
                omni_adw_node_append_overlay(parent, built, alignment)
            }
            index += 1
        }
        if renderChildren.contains(where: shouldExpandVertically) {
            omni_adw_node_set_expand(parent, -1, 1)
        }
        return parent
    }

    private static func overlayRenderableChildren(_ children: [SemanticNode]) -> [SemanticNode] {
        let hasTrailingDecorativeOverlay: (Int) -> Bool = { index in
            let trailingStart = index + 1
            guard trailingStart < children.count else { return false }
            return children[trailingStart...].contains(where: isDecorativeDrawing)
        }
        if let firstContent = children.firstIndex(where: { !isDecorativeDrawing($0) }),
           firstContent > 0,
           hasTrailingDecorativeOverlay(firstContent) {
            return Array(children[firstContent...])
        }
        return children
    }

    private static func shouldExpandVertically(_ node: SemanticNode) -> Bool {
        if let cached = activeVerticalExpandCache?[node.id] {
            return cached
        }
        let result: Bool
        switch node.kind {
        case .scroll(let axis, _, _):
            result = axis == .vertical
        case .image(let text):
            result = _OmniWebViewRegistry.payload(for: text) != nil
        case .webContent:
            result = true
        case .drawingIsland(.gradient):
            result = true
        case .button, .tapTarget:
            result = node.children.contains(where: shouldExpandVertically)
        case .modifier(.background("native/adwaita")):
            result = node.children
                .filter { $0.id.hasSuffix(".content") }
                .contains(where: shouldExpandVertically)
        case .modifier(.frame(_, let height, _, _, _, let maxHeight)):
            if height != nil || maxHeight == 0 {
                result = false
            } else if maxHeight != nil {
                result = true
            } else {
                result = node.children.contains(where: shouldExpandVertically)
            }
        case .modifier(let modifier) where modifierAllowsLayoutDescent(modifier):
            result = node.children.contains(where: shouldExpandVertically)
        case .group, .zstack, .stack, .flowLayout, .container:
            result = node.children.contains(where: shouldExpandVertically)
        default:
            result = false
        }
        if activeVerticalExpandCache != nil {
            activeVerticalExpandCache?[node.id] = result
        }
        return result
    }

    private static func shouldUseHomogeneousHorizontalBox(_ children: [SemanticNode]) -> Bool {
        let visibleChildren = children.filter { !isZeroWidthFrame($0) }
        guard visibleChildren.count > 1 else { return false }
        return visibleChildren.allSatisfy(hasRootFlexibleHorizontalFrame)
    }

    private static func webViewNode(for payload: _OmniWebViewPayload) -> OpaquePointer? {
        let urlString: String
        let htmlString: String?
        let baseURLString: String?
        switch payload.load {
        case .url(let url):
            urlString = url.absoluteString
            htmlString = nil
            baseURLString = nil
        case .html(let html, let baseURL):
            urlString = baseURL?.absoluteString ?? "about:blank"
            htmlString = html
            baseURLString = baseURL?.absoluteString
        }

        let scriptSources = payload.userScripts.map(\.source)
        var scriptTimes = payload.userScripts.map(\.injectionTime)
        var scriptMainFrameOnly = payload.userScripts.map { $0.forMainFrameOnly ? Int32(1) : Int32(0) }
        let contentRuleIdentifiers = payload.contentRules.map(\.identifier)
        let contentRuleSources = payload.contentRules.map(\.encodedRules)
        let handlerNames = payload.scriptMessageHandlerNames
        let requestHeaderNames = payload.requestHeaders.map(\.name)
        let requestHeaderValues = payload.requestHeaders.map(\.value)
        let cookieNames = payload.cookies.map(\.name)
        let cookieValues = payload.cookies.map(\.value)
        let cookieDomains = payload.cookies.map(\.domain)
        let cookiePaths = payload.cookies.map(\.path)
        var cookieExpires = payload.cookies.map { $0.expiresAt ?? -1 }
        var cookieSecure = payload.cookies.map { $0.isSecure ? Int32(1) : Int32(0) }
        var cookieHTTPOnly = payload.cookies.map { $0.isHTTPOnly ? Int32(1) : Int32(0) }

        return withCStringArray(scriptSources) { scriptSourcePointers in
            withCStringArray(contentRuleIdentifiers) { contentRuleIdentifierPointers in
                withCStringArray(contentRuleSources) { contentRuleSourcePointers in
                    withCStringArray(handlerNames) { handlerNamePointers in
                        withCStringArray(requestHeaderNames) { requestHeaderNamePointers in
                            withCStringArray(requestHeaderValues) { requestHeaderValuePointers in
                                withCStringArray(cookieNames) { cookieNamePointers in
                                    withCStringArray(cookieValues) { cookieValuePointers in
                                        withCStringArray(cookieDomains) { cookieDomainPointers in
                                            withCStringArray(cookiePaths) { cookiePathPointers in
                                                payload.stableIdentity.withCString { identityPointer in
                                                    urlString.withCString { urlPointer in
                                                        withOptionalCString(htmlString) { htmlPointer in
                                                            withOptionalCString(baseURLString) { baseURLPointer in
                                                                payload.fallbackText.withCString { fallbackPointer in
                                                                    withOptionalCString(payload.userAgentApplicationName) { applicationNamePointer in
                                                                        withOptionalCString(payload.customUserAgent) { customUserAgentPointer in
                                                                            withOptionalCString(payload.accessibilityLabel) { accessibilityLabelPointer in
                                                                                withOptionalCString(payload.accessibilityDescription) { accessibilityDescriptionPointer in
                                                                                    scriptTimes.withUnsafeMutableBufferPointer { scriptTimeBuffer in
                                                                                        scriptMainFrameOnly.withUnsafeMutableBufferPointer { mainFrameBuffer in
                                                                                            cookieExpires.withUnsafeMutableBufferPointer { cookieExpiresBuffer in
                                                                                                cookieSecure.withUnsafeMutableBufferPointer { cookieSecureBuffer in
                                                                                                    cookieHTTPOnly.withUnsafeMutableBufferPointer { cookieHTTPOnlyBuffer in
                                                                                                        omni_adw_web_view_new_ex(
                                                                                                            identityPointer,
                                                                                                            urlPointer,
                                                                                                            htmlPointer,
                                                                                                            baseURLPointer,
                                                                                                            fallbackPointer,
                                                                                                            requestHeaderNamePointers.baseAddress,
                                                                                                            requestHeaderValuePointers.baseAddress,
                                                                                                            Int32(requestHeaderNames.count),
                                                                                                            applicationNamePointer,
                                                                                                            customUserAgentPointer,
                                                                                                            payload.pageZoom,
                                                                                                            payload.allowsBackForwardNavigationGestures ? 1 : 0,
                                                                                                            payload.javaScriptCanOpenWindowsAutomatically ? 1 : 0,
                                                                                                            payload.javaScriptEnabled ? 1 : 0,
                                                                                                            payload.minimumFontSize,
                                                                                                            payload.isInspectable ? 1 : 0,
                                                                                                            payload.allowsInlineMediaPlayback ? 1 : 0,
                                                                                                            payload.mediaPlaybackRequiresUserGesture ? 1 : 0,
                                                                                                            scriptSourcePointers.baseAddress,
                                                                                                            scriptTimeBuffer.baseAddress,
                                                                                                            mainFrameBuffer.baseAddress,
                                                                                                            Int32(scriptSources.count),
                                                                                                            contentRuleIdentifierPointers.baseAddress,
                                                                                                            contentRuleSourcePointers.baseAddress,
                                                                                                            Int32(contentRuleIdentifiers.count),
                                                                                                            handlerNamePointers.baseAddress,
                                                                                                            Int32(handlerNames.count),
                                                                                                            cookieNamePointers.baseAddress,
                                                                                                            cookieValuePointers.baseAddress,
                                                                                                            cookieDomainPointers.baseAddress,
                                                                                                            cookiePathPointers.baseAddress,
                                                                                                            cookieExpiresBuffer.baseAddress,
                                                                                                            cookieSecureBuffer.baseAddress,
                                                                                                            cookieHTTPOnlyBuffer.baseAddress,
                                                                                                            Int32(cookieNames.count),
                                                                                                            accessibilityLabelPointer,
                                                                                                            accessibilityDescriptionPointer,
                                                                                                            nil,
                                                                                                            payload.messageCallback,
                                                                                                            payload.navigationCallback,
                                                                                                            payload.policyCallback,
                                                                                                            payload.responsePolicyCallback,
                                                                                                            payload.downloadDestinationCallback,
                                                                                                            payload.titleCallback,
                                                                                                            payload.progressCallback,
                                                                                                            payload.cookieCallback,
                                                                                                            payload.scriptDialogCallback,
                                                                                                            payload.callbackContext
                                                                                                        )
                                                                                                    }
                                                                                                }
                                                                                            }
                                                                                        }
                                                                                    }
                                                                                }
                                                                            }
                                                                        }
                                                                    }
                                                                }
                                                            }
                                                        }
                                                    }
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    private static func withOptionalCString<R>(_ value: String?, _ body: (UnsafePointer<CChar>?) -> R) -> R {
        guard let value else { return body(nil) }
        return value.withCString(body)
    }

    private static func withCStringArray<R>(_ values: [String], _ body: (UnsafeMutableBufferPointer<UnsafePointer<CChar>?>) -> R) -> R {
        var pointers: [UnsafePointer<CChar>?] = Array(repeating: nil, count: values.count)

        func recurse(_ index: Int) -> R {
            if index == values.count {
                return pointers.withUnsafeMutableBufferPointer { buffer in
                    body(buffer)
                }
            }
            return values[index].withCString { pointer in
                pointers[index] = pointer
                return recurse(index + 1)
            }
        }

        return recurse(0)
    }

    private static func hasFlexibleHorizontalFrame(_ node: SemanticNode) -> Bool {
        switch node.kind {
        case .modifier(.frame(_, _, _, let maxWidth, _, _)):
            return maxWidth == Int.max
        case .button, .tapTarget:
            return node.children.contains(where: hasFlexibleHorizontalFrame)
        case .modifier(let modifier) where modifierAllowsLayoutDescent(modifier):
            return node.children.contains(where: hasFlexibleHorizontalFrame)
        case .group, .zstack, .stack, .container:
            return node.children.contains(where: hasFlexibleHorizontalFrame)
        default:
            return false
        }
    }

    static func hasRootFlexibleHorizontalFrame(_ node: SemanticNode) -> Bool {
        switch node.kind {
        case .modifier(.frame(_, _, _, let maxWidth, _, _)):
            return maxWidth == Int.max
        case .button, .tapTarget:
            return node.children.contains(where: hasRootFlexibleHorizontalFrame)
        case .zstack, .modifier(.background("native/adwaita")):
            // An expanding decoration must not change the layout of its content.
            return node.children.first(where: { $0.id.hasSuffix(".content") })
                .map(hasRootFlexibleHorizontalFrame) ?? false
        case .modifier(let modifier) where modifierAllowsLayoutDescent(modifier):
            return node.children.contains(where: hasRootFlexibleHorizontalFrame)
        default:
            return false
        }
    }

    private static func isZeroWidthFrame(_ node: SemanticNode) -> Bool {
        switch node.kind {
        case .modifier(.frame(let width, _, _, let maxWidth, _, _)):
            return width == 0 || maxWidth == 0
        case .button, .tapTarget:
            return node.children.contains(where: isZeroWidthFrame)
        case .modifier(let modifier) where modifierAllowsLayoutDescent(modifier):
            return node.children.contains(where: isZeroWidthFrame)
        case .group, .zstack, .stack, .container:
            return node.children.contains(where: isZeroWidthFrame)
        default:
            return false
        }
    }

    private static func modifierAllowsLayoutDescent(_ modifier: SemanticModifier) -> Bool {
        switch modifier {
        case .opacity, .clip, .background, .padding, .accessibilityLabel, .accessibilityIdentifier, .accessibilityValue, .accessibilityHint, .help, .noOp, .foreground, .font, .shadow, .glass, .crt, .contextMenu, .dragSource:
            return true
        default:
            return false
        }
    }

    private static func modifiedContainer(_ modifier: SemanticModifier, children: [SemanticNode], context: BuildContext) -> OpaquePointer? {
        func primaryContent() -> OpaquePointer? {
            if let content = children.first(where: { $0.id.hasSuffix(".content") }) {
                return build(content, context: context)
            }
            if children.count == 2 {
                switch modifier {
                case .background:
                    return build(visibleChildren(forOverlayChildren: children).first ?? children[1], context: context)
                default:
                    break
                }
            }
            if let child = children.last {
                return build(child, context: context)
            }
            return nil
        }

        if case .background("native/adwaita") = modifier {
            guard let css = backgroundShapeCSSClass(from: children), css != "omni-bg-clear" else {
                return primaryContent()
            }
            guard let parent = omni_adw_frame_new(css, 0) else { return nil }
            let content = visibleChildren(forOverlayChildren: children)
            if context == .horizontal || context == .inline {
                omni_adw_node_set_expand(parent, content.contains(where: hasRootFlexibleHorizontalFrame) ? 1 : 0, -1)
            }
            for child in content {
                if let built = build(child, context: context) {
                    omni_adw_node_append(parent, built)
                }
            }
            return parent
        }

        let css: String
        switch modifier {
        case .dragSource(let actionID):
            guard let node = primaryContent() else { return nil }
            omni_adw_node_set_drag_source_action(node, Int32(actionID))
            return node
        case .contextMenu(let items):
            guard !items.isEmpty else { return primaryContent() }
            var ids = items.map { Int32($0.actionID) }
            guard let wrapper = items.map(\.label).withCStringArray({ labels in
                ids.withUnsafeMutableBufferPointer { idBuffer in
                    omni_adw_context_menu_new(labels, idBuffer.baseAddress, Int32(items.count))
                }
            }) else { return primaryContent() }
            if let content = primaryContent() {
                if children.contains(where: shouldExpandVertically) {
                    omni_adw_node_set_expand(wrapper, -1, 1)
                    omni_adw_node_set_expand(content, -1, 1)
                }
                omni_adw_node_append(wrapper, content)
            }
            return wrapper
        case .background("adw-dialog"):
            guard let parent = omni_adw_frame_new("card adw-dialog", 0) else { return nil }
            if context == .horizontal || context == .inline {
                omni_adw_node_set_expand(parent, 0, -1)
            }
            applyLayoutModifier(modifier, to: parent)
            for child in visibleChildren(forOverlayChildren: children) {
                if let built = build(child, context: context) {
                    omni_adw_node_append(parent, built)
                }
            }
            return parent
        case .foreground(let color):
            css = colorCSSClass(prefix: "omni-fg", color: color)
        case .background(let color):
            guard let parent = omni_adw_frame_new(colorCSSClass(prefix: "omni-bg", color: color), 0) else { return nil }
            if context == .horizontal || context == .inline {
                omni_adw_node_set_expand(parent, 0, -1)
            }
            applyLayoutModifier(modifier, to: parent)
            for child in visibleChildren(forOverlayChildren: children) {
                if let built = build(child, context: context) {
                    omni_adw_node_append(parent, built)
                }
            }
            return parent
        case .font(let size, let weight, let design, let italic):
            if let node = primaryContent() {
                if design == "monospaced" {
                    omni_adw_node_add_css_class(node, "omni-monospace-text")
                }
                omni_adw_node_apply_font(node, size ?? 0, weight ?? "", italic ? 1 : 0)
                return node
            }
            return nil
        case .help(let text), .accessibilityHint(let text):
            if let node = primaryContent() {
                omni_adw_node_set_accessibility_description(node, text)
                return node
            }
            return nil
        case .accessibilityValue(let value):
            if let node = primaryContent() {
                omni_adw_node_set_accessibility_value(node, value)
                return node
            }
            return nil
        case .clip:
            guard containsWebContent(children) else { return primaryContent() }
            guard let content = primaryContent() else { return nil }
            guard let wrapper = omni_adw_frame_new("omni-clip", 0) else { return content }
            omni_adw_node_set_expand(wrapper, 1, 1)
            omni_adw_node_append(wrapper, content)
            return wrapper
        case .glass(let descriptor):
            guard let content = primaryContent() else { return nil }
            guard !descriptor.hasPrefix("identity") else { return content }
            var classes = ["omni-glass"]
            if descriptor.hasPrefix("clear") { classes.append("omni-glass-clear") }
            if descriptor.contains("capsule") { classes.append("omni-capsule") }
            if descriptor.contains("interactive") { classes.append("omni-interactive") }
            if let start = descriptor.range(of: "cornerRadius:"),
               let radius = Double(descriptor[start.upperBound...].prefix { $0 != ")" }),
               radius.isFinite, radius >= 0 {
                let name = "omni-radius-" + String(Int((min(radius, 100_000) * 100).rounded()))
                omni_adw_register_dynamic_css(".omni-glass.\(name) { border-radius: \(radius)px; }")
                classes.append(name)
            }
            guard let surface = omni_adw_frame_new(classes.joined(separator: " "), 0) else { return content }
            omni_adw_node_append(surface, content)
            return surface
        case .shadow(let color, let radius, let x, let y):
            guard let node = primaryContent() else { return nil }
            if let css = shadowCSSClass(color: color, radius: radius, x: x, y: y) {
                omni_adw_node_add_css_class(node, css)
            }
            return node
        case .noOp(let hint) where hint.hasPrefix("adwaita:"):
            guard let node = primaryContent() else { return nil }
            omni_adw_node_add_css_class(node, String(hint.dropFirst("adwaita:".count)))
            return node
        case .crt(let style):
            guard let content = primaryContent() else { return nil }
            let options = style.split(separator: ".")
            if options.contains("identity") { return content }
            let phosphor: Int32 = options.contains("amber") ? 2 : (options.contains("terminal") ? 1 : 0)
            return omni_adw_crt_new(content, phosphor, options.contains("scanline") || style == "terminal" ? 1 : 0,
                                    options.contains("vignette") || style == "terminal" ? 1 : 0)
        case .accessibilityLabel, .noOp:
            return primaryContent()
        case .badge:
            css = "accent"
        case .accessibilityIdentifier:
            if children.count == 1, let child = children.first {
                return build(child, context: context)
            }
            return container(vertical: true, spacing: 0, children: children, context: context)
        case .frame(let width, let height, let minWidth, let maxWidth, let minHeight, let maxHeight):
            if let node = primaryContent() {
                let modifierToApply: SemanticModifier
                if (context == .horizontal || context == .inline),
                   maxWidth == Int.max,
                   children.contains(where: { switchStyledRow(in: $0) != nil }) {
                    modifierToApply = .frame(width: width, height: height, minWidth: minWidth, maxWidth: nil, minHeight: minHeight, maxHeight: maxHeight)
                } else {
                    modifierToApply = modifier
                }
                applyLayoutModifier(modifierToApply, to: node)
                return node
            }
            css = ""
        case .padding, .opacity, .offset:
            if let node = primaryContent() {
                applyLayoutModifier(modifier, to: node)
                return node
            }
            css = ""
        }
        guard let parent = omni_adw_frame_new(css, 0) else { return nil }
        applyLayoutModifier(modifier, to: parent)
        for child in children {
            if let built = build(child, context: context) {
                omni_adw_node_append(parent, built)
            }
        }
        return parent
    }

    private static func backgroundShapeCSSClass(from children: [SemanticNode]) -> String? {
        guard let background = children.first(where: { $0.id.hasSuffix(".background") }),
              let style = firstBackgroundShapeStyle(in: background)
        else {
            return nil
        }
        switch style {
        case .color(let color):
            return colorCSSClass(prefix: "omni-bg", color: color)
        case .gradient(let colors, let startX, let startY, let endX, let endY):
            return gradientCSSClass(
                colors: colors,
                startX: startX,
                startY: startY,
                endX: endX,
                endY: endY
            )
        }
    }

    private static func containsWebContent(_ nodes: [SemanticNode]) -> Bool {
        nodes.contains(where: containsWebContent)
    }

    private static func containsWebContent(_ node: SemanticNode) -> Bool {
        if case .webContent = node.kind { return true }
        return node.children.contains(where: containsWebContent)
    }

    private static func stripAdwaitaGlassDecoration(from node: SemanticNode) -> SemanticNode? {
        switch node.kind {
        case .modifier(.background("native/adwaita")):
            return node.children.first(where: { $0.id.hasSuffix(".content") })
                .flatMap(stripAdwaitaGlassDecoration)
        case .modifier(.shadow), .modifier(.opacity), .modifier(.clip), .modifier(.foreground),
             .modifier(.font), .modifier(.padding), .modifier(.accessibilityLabel),
             .modifier(.accessibilityIdentifier), .modifier(.accessibilityValue),
             .modifier(.accessibilityHint), .modifier(.help), .modifier(.noOp):
            return node.children.last.flatMap(stripAdwaitaGlassDecoration)
        default:
            return node
        }
    }

    private static func stripAdwaitaGlassDecorationForLabel(from node: SemanticNode) -> SemanticNode? {
        if case .disabledButton = node.kind {
            return node.children.last.flatMap(stripAdwaitaGlassDecorationForLabel)
        }
        if let stripped = stripAdwaitaGlassDecoration(from: node), stripped.id != node.id || "\(stripped.kind)" != "\(node.kind)" {
            return stripAdwaitaGlassDecorationForLabel(from: stripped)
        }
        return node
    }

    private static func disabledButtonLabel(_ label: String, children: [SemanticNode]) -> String {
        let trimmed = label.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty && !trimmed.hasPrefix("glass(") {
            return trimmed
        }
        for child in children {
            if let stripped = stripAdwaitaGlassDecorationForLabel(from: child) {
                let candidate = accessibleLabel(for: stripped)
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                if !candidate.isEmpty && candidate != "Action" && !candidate.hasPrefix("glass(") {
                    return candidate
                }
            }
        }
        return trimmed.isEmpty ? "Disabled" : trimmed
    }

    private enum BackgroundShapeStyle {
        case color(String)
        case gradient(colors: [String], startX: Double, startY: Double, endX: Double, endY: Double)
    }

    private static func firstBackgroundShapeStyle(in node: SemanticNode) -> BackgroundShapeStyle? {
        switch node.kind {
        case .drawingIsland(.shape(_, let fill, let stroke)):
            return (fill ?? stroke).map(BackgroundShapeStyle.color)
        case .drawingIsland(.gradient(let colors, let startX, let startY, let endX, let endY)):
            return .gradient(colors: colors, startX: startX, startY: startY, endX: endX, endY: endY)
        case .modifier(.opacity(let alpha)):
            guard let style = node.children.lazy.compactMap(firstBackgroundShapeStyle).first else { return nil }
            switch style {
            case .color(let color):
                return .color(colorString(color, multiplyingAlphaBy: alpha))
            case .gradient(let colors, let startX, let startY, let endX, let endY):
                return .gradient(
                    colors: colors.map { colorString($0, multiplyingAlphaBy: alpha) },
                    startX: startX,
                    startY: startY,
                    endX: endX,
                    endY: endY
                )
            }
        case .modifier(.background("native/adwaita")):
            return node.children.lazy.compactMap(firstBackgroundShapeStyle).first
        default:
            return node.children.lazy.compactMap(firstBackgroundShapeStyle).first
        }
    }

    private static func colorString(_ color: String, multiplyingAlphaBy alpha: Double) -> String {
        let parts = color.split(separator: "|", maxSplits: 1, omittingEmptySubsequences: false)
        let base = parts.first.map(String.init) ?? color
        let existingAlpha = parts.dropFirst().first.flatMap { Double($0) } ?? 1.0
        return "\(base)|\(max(0, min(1, existingAlpha * alpha)))"
    }

    private static func colorCSSClass(prefix: String, color: String) -> String {
        let normalized = color.lowercased()
        let parts = normalized.split(separator: "|", maxSplits: 1, omittingEmptySubsequences: false)
        let base = parts.first.map(String.init) ?? normalized
        let alpha = parts.dropFirst().first.flatMap { Double($0) } ?? 1.0
        if alpha <= 0.01 || base == "clear" {
            return "\(prefix)-clear"
        }
        if let cssColor = concreteCSSColor(base: base, alpha: alpha) {
            return dynamicColorCSSClass(prefix: prefix, base: base, alpha: alpha, cssColor: cssColor)
        }
        // The fixed classes rank below the default text color, which would win on labels and icons.
        if prefix == "omni-fg" {
            switch base {
            case "accentcolor", "tint":
                if alpha > 0.999 {
                    return dynamicColorCSSClass(prefix: prefix, base: base, alpha: alpha, cssColor: "@accent_color")
                }
            case "red", "orange", "yellow", "green", "mint", "teal", "cyan", "blue", "indigo", "purple", "pink", "brown":
                if let cssColor = cssColorLiteral(color) {
                    return dynamicColorCSSClass(prefix: prefix, base: base, alpha: alpha, cssColor: cssColor)
                }
            default:
                break
            }
        }
        switch base {
        case "primary":
            return "\(prefix)-primary"
        case "orange":
            return alpha < 0.5 ? "\(prefix)-orange-muted" : "\(prefix)-orange"
        case "accentcolor", "tint":
            if alpha < 0.999, let cssColor = cssColorLiteral(color) {
                return dynamicColorCSSClass(prefix: prefix, base: base, alpha: alpha, cssColor: cssColor)
            }
            return "\(prefix)-accent"
        case "secondary":
            return "\(prefix)-secondary"
        case "tertiary":
            return "\(prefix)-tertiary"
        case "quaternary":
            return "\(prefix)-quaternary"
        case "white":
            return alpha < 0.5 ? "\(prefix)-white-muted" : "\(prefix)-white"
        case "black":
            return alpha < 0.5 ? "\(prefix)-black-muted" : "\(prefix)-black"
        case "gray", "grey":
            return "\(prefix)-gray"
        case "bar":
            return prefix == "omni-bg" ? "\(prefix)-material-bar" : "\(prefix)-native"
        case "background":
            return prefix == "omni-bg" ? "\(prefix)-material-background" : "\(prefix)-native"
        case "ultrathickmaterial":
            return prefix == "omni-bg" ? "\(prefix)-material-ultra-thick" : "\(prefix)-native"
        case "thickmaterial":
            return prefix == "omni-bg" ? "\(prefix)-material-thick" : "\(prefix)-native"
        case "regularmaterial":
            return prefix == "omni-bg" ? "\(prefix)-material-regular" : "\(prefix)-native"
        case "thinmaterial":
            return prefix == "omni-bg" ? "\(prefix)-material-thin" : "\(prefix)-native"
        case "ultrathinmaterial":
            return prefix == "omni-bg" ? "\(prefix)-material-ultra-thin" : "\(prefix)-native"
        case "red", "yellow", "green", "mint", "teal", "cyan", "blue", "indigo", "purple", "pink", "brown":
            return alpha < 0.5 ? "\(prefix)-\(base)-muted" : "\(prefix)-\(base)"
        default:
            return "\(prefix)-native"
        }
    }

    private static func dynamicColorCSSClass(prefix: String, base: String, alpha: Double, cssColor: String) -> String {
        let cacheKey = "\(prefix)|\(base)|\(alpha)"
        if let cached = dynamicColorClassCache[cacheKey] {
            return cached
        }
        let className = "\(prefix)-dynamic-\(fnv1aHex(cacheKey))"
        let rule: String
        if prefix == "omni-fg" {
            rule = ".\(className), .\(className) label, .\(className) image { color: \(cssColor); }"
        } else {
            rule = ".\(className) { background: \(cssColor); background-color: \(cssColor); }"
        }
        rule.withCString { omni_adw_register_dynamic_css($0) }
        dynamicColorClassCache[cacheKey] = className
        return className
    }

    private static func gradientCSSClass(colors: [String], startX: Double, startY: Double, endX: Double, endY: Double) -> String? {
        let cacheKey = "\(colors.joined(separator: ","))|\(startX)|\(startY)|\(endX)|\(endY)"
        if let cached = dynamicGradientClassCache[cacheKey] {
            return cached
        }
        let cssStops = colors.compactMap(cssColorLiteral)
        guard cssStops.count >= 2 else {
            return colors.first.map { colorCSSClass(prefix: "omni-bg", color: $0) }
        }
        let className = "omni-bg-gradient-\(fnv1aHex(cacheKey))"
        let direction = gradientDirection(startX: startX, startY: startY, endX: endX, endY: endY)
        let gradient = "linear-gradient(\(direction), \(cssStops.joined(separator: ", ")))"
        let rule = ".\(className) { background: \(gradient); background-image: \(gradient); background-color: \(cssStops.first ?? "transparent"); }"
        rule.withCString { omni_adw_register_dynamic_css($0) }
        dynamicGradientClassCache[cacheKey] = className
        return className
    }

    private static func shadowCSSClass(color: String, radius: Int, x: Int, y: Int) -> String? {
        guard radius > 0 || x != 0 || y != 0 else {
            return nil
        }
        let cacheKey = "\(color)|\(radius)|\(x)|\(y)"
        if let cached = dynamicShadowClassCache[cacheKey] {
            return cached
        }
        guard let cssColor = cssColorLiteral(color),
              cssColor != "transparent"
        else {
            return nil
        }
        let className = "omni-shadow-\(fnv1aHex(cacheKey))"
        let blur = max(1, radius)
        let rule = ".\(className), .\(className) label { text-shadow: \(x)px \(y)px \(blur)px \(cssColor); } .\(className) { box-shadow: \(x)px \(y)px \(blur)px \(cssColor); }"
        rule.withCString { omni_adw_register_dynamic_css($0) }
        dynamicShadowClassCache[cacheKey] = className
        return className
    }

    private static func crtScanlineOverlayCSSClass(from children: [SemanticNode]) -> String? {
        let fillColors = children.compactMap(scanlineFillColor)
        guard fillColors.count == children.count, fillColors.count >= 3 else { return nil }
        let color = fillColors[0]
        guard fillColors.allSatisfy({ $0 == color }) else {
            return nil
        }
        if let cached = dynamicScanlineClassCache[color] {
            return cached
        }
        guard let cssColor = cssColorLiteral(color),
              cssColor != "transparent"
        else {
            return nil
        }
        let className = "omni-crt-scanlines-\(fnv1aHex(color))"
        let rule = ".\(className) { background-image: repeating-linear-gradient(to bottom, \(cssColor) 0px, \(cssColor) 1px, transparent 1px, transparent 3px); background-color: transparent; }"
        rule.withCString { omni_adw_register_dynamic_css($0) }
        let result = "omni-crt-overlay \(className)"
        dynamicScanlineClassCache[color] = result
        return result
    }

    private static func crtScanlineOverlayRun(in children: [SemanticNode], startingAt start: Int) -> (css: String, count: Int)? {
        guard children.indices.contains(start) else { return nil }
        var index = start
        var run: [SemanticNode] = []
        while children.indices.contains(index), scanlineFillColor(in: children[index]) != nil {
            run.append(children[index])
            index += 1
        }
        guard let css = crtScanlineOverlayCSSClass(from: run) else { return nil }
        return (css, run.count)
    }

    private static func scanlineFillColor(in node: SemanticNode) -> String? {
        switch node.kind {
        case .drawingIsland(.shape(let name, let fill, _)):
            guard name == "path" || name == "rectangle" else { return nil }
            return fill
        case .modifier(.opacity(let alpha)):
            guard let color = node.children.lazy.compactMap(scanlineFillColor).first else { return nil }
            return colorString(color, multiplyingAlphaBy: alpha)
        case .modifier(let modifier) where modifierAllowsLayoutDescent(modifier):
            return node.children.lazy.compactMap(scanlineFillColor).first
        case .group, .stack, .zstack, .container:
            return node.children.count == 1 ? node.children.lazy.compactMap(scanlineFillColor).first : nil
        default:
            return nil
        }
    }

    private static func gradientDirection(startX: Double, startY: Double, endX: Double, endY: Double) -> String {
        let dx = endX - startX
        let dy = endY - startY
        if abs(dx) < 0.001 {
            return dy >= 0 ? "to bottom" : "to top"
        }
        if abs(dy) < 0.001 {
            return dx >= 0 ? "to right" : "to left"
        }
        if dx >= 0, dy >= 0 { return "to bottom right" }
        if dx < 0, dy >= 0 { return "to bottom left" }
        if dx >= 0, dy < 0 { return "to top right" }
        return "to top left"
    }

    /// The CSS color for a window's accent, or nil to keep the desktop's own.
    static func accentCSS(for tint: Color) -> String? {
        tint.name == Color.accentColor.name ? nil : cssColorLiteral(tint.rawValue)
    }

    private static func cssColorLiteral(_ color: String) -> String? {
        let normalized = color.lowercased()
        let parts = normalized.split(separator: "|", maxSplits: 1, omittingEmptySubsequences: false)
        let base = parts.first.map(String.init) ?? normalized
        let alpha = parts.dropFirst().first.flatMap { Double($0) } ?? 1.0
        if alpha <= 0.01 || base == "clear" { return "transparent" }
        if let cssColor = concreteCSSColor(base: base, alpha: alpha) {
            return cssColor
        }
        switch base {
        case "black":
            return rgbaCSS(red: 0, green: 0, blue: 0, alpha: alpha)
        case "white":
            return rgbaCSS(red: 1, green: 1, blue: 1, alpha: alpha)
        case "gray", "grey":
            return rgbaCSS(red: 142.0 / 255.0, green: 142.0 / 255.0, blue: 147.0 / 255.0, alpha: alpha)
        case "red":
            return rgbaCSS(red: 1, green: 69.0 / 255.0, blue: 58.0 / 255.0, alpha: alpha)
        case "orange":
            return rgbaCSS(red: 1, green: 149.0 / 255.0, blue: 0, alpha: alpha)
        case "yellow":
            return rgbaCSS(red: 191.0 / 255.0, green: 127.0 / 255.0, blue: 0, alpha: alpha)
        case "green":
            return rgbaCSS(red: 36.0 / 255.0, green: 138.0 / 255.0, blue: 61.0 / 255.0, alpha: alpha)
        case "mint":
            return rgbaCSS(red: 0, green: 166.0 / 255.0, blue: 153.0 / 255.0, alpha: alpha)
        case "teal":
            return rgbaCSS(red: 10.0 / 255.0, green: 127.0 / 255.0, blue: 143.0 / 255.0, alpha: alpha)
        case "cyan":
            return rgbaCSS(red: 0, green: 122.0 / 255.0, blue: 153.0 / 255.0, alpha: alpha)
        case "blue", "accentcolor", "tint":
            return rgbaCSS(red: 10.0 / 255.0, green: 132.0 / 255.0, blue: 1, alpha: alpha)
        case "indigo":
            return rgbaCSS(red: 94.0 / 255.0, green: 92.0 / 255.0, blue: 230.0 / 255.0, alpha: alpha)
        case "purple":
            return rgbaCSS(red: 175.0 / 255.0, green: 82.0 / 255.0, blue: 222.0 / 255.0, alpha: alpha)
        case "pink":
            return rgbaCSS(red: 1, green: 45.0 / 255.0, blue: 85.0 / 255.0, alpha: alpha)
        case "brown":
            return rgbaCSS(red: 142.0 / 255.0, green: 110.0 / 255.0, blue: 83.0 / 255.0, alpha: alpha)
        default:
            return nil
        }
    }

    private static func concreteCSSColor(base: String, alpha: Double) -> String? {
        if let components = rgbComponents(from: base) {
            return rgbaCSS(
                red: components.red,
                green: components.green,
                blue: components.blue,
                alpha: components.alpha * alpha
            )
        }
        if let components = hsbComponents(from: base) {
            let rgb = rgbFromHSB(hue: components.hue, saturation: components.saturation, brightness: components.brightness)
            return rgbaCSS(red: rgb.red, green: rgb.green, blue: rgb.blue, alpha: alpha)
        }
        if let components = hexComponents(from: base) {
            return rgbaCSS(
                red: components.red,
                green: components.green,
                blue: components.blue,
                alpha: components.alpha * alpha
            )
        }
        return nil
    }

    private static func rgbComponents(from raw: String) -> (red: Double, green: Double, blue: Double, alpha: Double)? {
        guard let marker = raw.range(of: "rgba(") ?? raw.range(of: "rgb("),
              let end = raw[marker.upperBound...].firstIndex(of: ")")
        else { return nil }
        let body = raw[marker.upperBound..<end]
        let parts = body.split(separator: ",", omittingEmptySubsequences: false)
        guard parts.count >= 3,
              let red = Double(parts[0].trimmingCharacters(in: .whitespacesAndNewlines)),
              let green = Double(parts[1].trimmingCharacters(in: .whitespacesAndNewlines)),
              let blue = Double(parts[2].trimmingCharacters(in: .whitespacesAndNewlines))
        else { return nil }
        let componentAlpha = parts.count >= 4
            ? Double(parts[3].trimmingCharacters(in: .whitespacesAndNewlines)).map { normalizedAlphaComponent($0) } ?? 1.0
            : 1.0
        return (
            normalizedColorComponent(red),
            normalizedColorComponent(green),
            normalizedColorComponent(blue),
            componentAlpha
        )
    }

    private static func hsbComponents(from raw: String) -> (hue: Double, saturation: Double, brightness: Double)? {
        guard let marker = raw.range(of: "hsb("),
              let end = raw[marker.upperBound...].firstIndex(of: ")")
        else { return nil }
        let body = raw[marker.upperBound..<end]
        let values = body
            .split(separator: ",", omittingEmptySubsequences: false)
            .compactMap { Double($0.trimmingCharacters(in: .whitespacesAndNewlines)) }
        guard values.count >= 3 else { return nil }
        return (values[0], values[1], values[2])
    }

    private static func hexComponents(from raw: String) -> (red: Double, green: Double, blue: Double, alpha: Double)? {
        guard raw.hasPrefix("#") else { return nil }
        let hex = String(raw.dropFirst())
        let expanded: String
        switch hex.count {
        case 3, 4:
            expanded = hex.map { "\($0)\($0)" }.joined()
        case 6, 8:
            expanded = hex
        default:
            return nil
        }
        guard let value = UInt64(expanded, radix: 16) else { return nil }
        if expanded.count == 8 {
            return (
                Double((value >> 24) & 0xff) / 255.0,
                Double((value >> 16) & 0xff) / 255.0,
                Double((value >> 8) & 0xff) / 255.0,
                Double(value & 0xff) / 255.0
            )
        }
        return (
            Double((value >> 16) & 0xff) / 255.0,
            Double((value >> 8) & 0xff) / 255.0,
            Double(value & 0xff) / 255.0,
            1.0
        )
    }

    private static func normalizedColorComponent(_ value: Double) -> Double {
        if value > 1.0 {
            return max(0, min(1, value / 255.0))
        }
        return max(0, min(1, value))
    }

    private static func normalizedAlphaComponent(_ value: Double) -> Double {
        if value > 1.0 {
            return max(0, min(1, value / 255.0))
        }
        return max(0, min(1, value))
    }

    private static func rgbFromHSB(hue: Double, saturation: Double, brightness: Double) -> (red: Double, green: Double, blue: Double) {
        let h = hue - floor(hue)
        let s = max(0, min(1, saturation))
        let v = max(0, min(1, brightness))
        if s <= 0 {
            return (v, v, v)
        }
        let sector = h * 6.0
        let i = floor(sector)
        let f = sector - i
        let p = v * (1.0 - s)
        let q = v * (1.0 - s * f)
        let t = v * (1.0 - s * (1.0 - f))
        switch Int(i) % 6 {
        case 0: return (v, t, p)
        case 1: return (q, v, p)
        case 2: return (p, v, t)
        case 3: return (p, q, v)
        case 4: return (t, p, v)
        default: return (v, p, q)
        }
    }

    private static func rgbaCSS(red: Double, green: Double, blue: Double, alpha: Double) -> String {
        let redByte = Int(round(max(0, min(1, red)) * 255.0))
        let greenByte = Int(round(max(0, min(1, green)) * 255.0))
        let blueByte = Int(round(max(0, min(1, blue)) * 255.0))
        let clampedAlpha = max(0, min(1, alpha))
        if clampedAlpha >= 0.9995 {
            return String(format: "#%02x%02x%02x", redByte, greenByte, blueByte)
        }
        return "rgba(\(redByte), \(greenByte), \(blueByte), \(String(format: "%.3f", clampedAlpha)))"
    }

    private static func fnv1aHex(_ string: String) -> String {
        var hash: UInt64 = 0xcbf29ce484222325
        for byte in string.utf8 {
            hash ^= UInt64(byte)
            hash &*= 0x100000001b3
        }
        return String(hash, radix: 16)
    }

    private static func visibleChildren(forOverlayChildren children: [SemanticNode]) -> [SemanticNode] {
        if let content = children.first(where: { $0.id.hasSuffix(".content") }) {
            return [content]
        }
        let nonDecorative = children.filter { !isDecorativeDrawing($0) }
        return nonDecorative.isEmpty ? children : nonDecorative
    }

    private static func isDecorativeDrawing(_ node: SemanticNode) -> Bool {
        switch node.kind {
        case .drawingIsland:
            return true
        case .modifier(.background), .modifier(.shadow), .modifier(.glass), .modifier(.crt), .modifier(.opacity), .modifier(.offset):
            return node.children.allSatisfy(isDecorativeDrawing)
        case .group, .zstack, .stack:
            return !node.children.isEmpty && node.children.allSatisfy(isDecorativeDrawing)
        default:
            return false
        }
    }

    private static func applySymbolicButtonLabel(_ node: SemanticNode, to button: OpaquePointer) {
        var symbols: [String] = []
        var labels: [String] = []
        var stacked = false
        func collect(_ part: SemanticNode) {
            switch part.kind {
            case .image(let symbol): symbols.append(symbol)
            case .text(let text): if !text.isEmpty { labels.append(text) }
            case .stack(axis: .vertical, _): stacked = true
            default: break
            }
            for child in part.children { collect(child) }
        }
        for child in node.children { collect(child) }
        guard let symbol = symbols.first else { return }
        let title = stacked ? (labels.first ?? "") : labels.joined(separator: " ")
        let subtitle = stacked ? labels.dropFirst().joined(separator: " ") : ""
        omni_adw_button_set_content(button, symbol, title, subtitle, symbols.dropFirst().first ?? "")
    }

    private static func rendersComplexButtonContent(_ node: SemanticNode) -> Bool {
        guard node.children.count == 1, let child = node.children.first else { return false }
        return !isSimpleButtonLabel(child)
    }

    private static func rendersAsInlineButton(_ node: SemanticNode, context: BuildContext) -> Bool {
        guard rendersInlineButtonContent(node) else { return false }
        return context == .inline
    }

    private static func rendersInlineButtonContent(_ node: SemanticNode) -> Bool {
        guard node.children.count == 1, let child = node.children.first else { return false }
        return isSimpleButtonLabel(child)
    }

    private static func isSimpleButtonLabel(_ node: SemanticNode) -> Bool {
        switch node.kind {
        case .text, .image, .webContent:
            return true
        case .group, .stack, .zstack:
            return node.children.allSatisfy(isSimpleButtonLabel)
        case .modifier(.foreground), .modifier(.background), .modifier(.font), .modifier(.padding), .modifier(.opacity), .modifier(.frame), .modifier(.accessibilityLabel), .modifier(.accessibilityIdentifier), .modifier(.accessibilityValue), .modifier(.accessibilityHint), .modifier(.contextMenu), .modifier(.noOp):
            return node.children.allSatisfy(isSimpleButtonLabel)
        default:
            return false
        }
    }

    private static func foregroundCSSClass(in node: SemanticNode) -> String? {
        if case .modifier(.foreground(let color)) = node.kind {
            return colorCSSClass(prefix: "omni-fg", color: color)
        }
        for child in node.children {
            if let css = foregroundCSSClass(in: child) {
                return css
            }
        }
        return nil
    }

    private static func applyLayoutModifier(_ modifier: SemanticModifier, to node: OpaquePointer) {
        let cellWidth = 1
        let cellHeight = 1
        let marginUnit = 1
        switch modifier {
        case .frame(let width, let height, let minWidth, let maxWidth, let minHeight, let maxHeight):
            let resolvedWidth = width ?? (maxWidth == 0 ? 0 : nil)
            let resolvedHeight = height ?? (maxHeight == 0 ? 0 : nil)
            omni_adw_node_apply_layout(
                node,
                scaled(resolvedWidth, by: cellWidth),
                scaled(resolvedHeight, by: cellHeight),
                scaled(minWidth, by: cellWidth),
                scaled(minHeight, by: cellHeight),
                -1, -1, -1, -1,
                -1
            )
            if width != nil || height != nil {
                omni_adw_node_set_expand(
                    node,
                    width == nil ? -1 : 0,
                    height == nil ? -1 : 0
                )
            }
            if maxWidth != nil || maxHeight != nil {
                omni_adw_node_set_visible(node, maxWidth == 0 || maxHeight == 0 ? 0 : 1)
                omni_adw_node_set_expand(
                    node,
                    maxWidth == nil ? -1 : (maxWidth == 0 ? 0 : 1),
                    maxHeight == nil ? -1 : (maxHeight == 0 ? 0 : 1)
                )
            }
        case .padding(let top, let leading, let bottom, let trailing):
            omni_adw_node_apply_layout(
                node,
                -1, -1, -1, -1,
                Int32(max(0, top * marginUnit)),
                Int32(max(0, leading * marginUnit)),
                Int32(max(0, bottom * marginUnit)),
                Int32(max(0, trailing * marginUnit)),
                -1
            )
        case .opacity(let alpha):
            omni_adw_node_apply_layout(node, -1, -1, -1, -1, -1, -1, -1, -1, max(0, min(1, alpha)))
        case .offset(let x, let y):
            omni_adw_node_apply_layout(
                node,
                -1, -1, -1, -1,
                Int32(max(0, y * marginUnit)),
                Int32(max(0, x * marginUnit)),
                -1, -1,
                -1
            )
        default:
            break
        }
    }

    private static func scaled(_ value: Int?, by scale: Int) -> Int32 {
        guard let value else { return -1 }
        return Int32(max(0, value) * scale)
    }

    private static func semanticContainer(_ role: SemanticContainerRole, children: [SemanticNode], context: BuildContext) -> OpaquePointer? {
        if role == .form {
            guard let parent = omni_adw_form_new() else { return nil }
            for child in formRows(from: children) {
                if let built = buildSettingsRow(child, context: .settings) {
                    omni_adw_node_append(parent, built)
                }
            }
            return parent
        }

        if role == .list {
            if isEmptyListContent(children) {
                return omni_adw_box_new(1, 0)
            }
            if let simpleList = simpleListRows(from: children),
               context == .sidebar || simpleList.shouldUseCompactRenderer {
                var ids = simpleList.rows.map { Int32($0.actionID ?? 0) }
                let labels = simpleList.rows.map(\.label)
                var depths = simpleList.rows.map { Int32($0.depth) }
                var fontSizes = simpleList.rows.map { $0.fontSize ?? 0 }
                let fontWeights = simpleList.rows.map { $0.fontWeight ?? "" }
                var fontItalics = simpleList.rows.map { $0.fontItalic ? Int32(1) : Int32(0) }
                let cssClasses = simpleList.rows.map { $0.foregroundCSSClass ?? "" }
                let list = labels.withCStringArray { labelPointers in
                    fontWeights.withCStringArray { weightPointers in
                        cssClasses.withCStringArray { cssPointers in
                            ids.withUnsafeMutableBufferPointer { idBuffer in
                                depths.withUnsafeMutableBufferPointer { depthBuffer in
                                    fontSizes.withUnsafeMutableBufferPointer { fontSizeBuffer in
                                        fontItalics.withUnsafeMutableBufferPointer { fontItalicBuffer in
                                            if context == .sidebar {
                                                omni_adw_sidebar_list_new(labelPointers, idBuffer.baseAddress, depthBuffer.baseAddress, fontSizeBuffer.baseAddress, weightPointers, fontItalicBuffer.baseAddress, cssPointers, Int32(simpleList.rows.count))
                                            } else if simpleList.rows.count >= 128 {
                                                omni_adw_string_list_new(labelPointers, idBuffer.baseAddress, fontSizeBuffer.baseAddress, weightPointers, fontItalicBuffer.baseAddress, cssPointers, Int32(simpleList.rows.count))
                                            } else {
                                                omni_adw_plain_list_new(labelPointers, idBuffer.baseAddress, fontSizeBuffer.baseAddress, weightPointers, fontItalicBuffer.baseAddress, cssPointers, Int32(simpleList.rows.count))
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
                guard let list else { return nil }
                if context != .sidebar {
                    for (index, row) in simpleList.rows.enumerated() {
                        if let symbol = row.symbol { omni_adw_list_row_set_symbol(list, Int32(index), symbol) }
                    }
                }
                if let scroll = simpleList.scroll {
                    return wrapInScroll(list, axis: scroll.axis, offset: scroll.offset)
                }
                return wrapInScroll(list, axis: .vertical, offset: 0)
            }
            guard let parent = omni_adw_list_new() else { return nil }

            func appendListNode(_ node: SemanticNode) {
                func appendRenderableChildren(_ children: [SemanticNode]) {
                    for child in children {
                        switch child.kind {
                        case .empty, .spacer, .drawingIsland:
                            continue
                        default:
                            appendListNode(child)
                        }
                    }
                }

                switch node.kind {
                case .scroll:
                    appendRenderableChildren(node.children)
                case .section(let header, let footer):
                    if !header.isEmpty, let builtHeader = omni_adw_text_new(header) {
                        omni_adw_node_append(parent, builtHeader)
                    }
                    appendRenderableChildren(node.children)
                    if !footer.isEmpty, let builtFooter = omni_adw_text_new(footer) {
                        omni_adw_node_append(parent, builtFooter)
                    }
                case .group, .stack(axis: .vertical, _), .container(.lazyVStack):
                    appendRenderableChildren(node.children)
                case .modifier(let modifier) where modifierAllowsLayoutDescent(modifier):
                    let semanticChildren = node.children.filter { child in
                        switch child.kind {
                        case .empty, .spacer, .drawingIsland:
                            return false
                        default:
                            return true
                        }
                    }
                    if semanticChildren.count == 1 {
                        appendListNode(semanticChildren[0])
                    } else if let built = build(node, context: context) {
                        omni_adw_node_append(parent, built)
                    }
                default:
                    if let built = build(node, context: context) {
                        omni_adw_node_append(parent, built)
                    }
                }
            }

            for child in children {
                appendListNode(child)
            }
            return wrapInScroll(parent, axis: .vertical, offset: 0)
        }

        if role == .navigationSplitView {
            return navigationSplitContainer(children: children)
        }

        let css: String
        let spacing: Int32
        switch role {
        case .form:
            css = "card"
            spacing = 8
        case .list:
            css = "boxed-list"
            spacing = 0
        case .navigationSplitView:
            css = "navigation-view"
            spacing = 8
        case .navigationStack:
            css = "navigation-view"
            spacing = 6
        case .lazyVStack:
            css = "view"
            spacing = 6
        }
        guard let parent = omni_adw_frame_new(css, spacing) else { return nil }
        for child in children {
            if let built = build(child, context: context) {
                omni_adw_node_append(parent, built)
            }
        }
        return parent
    }

    private static func buildSettingsRow(_ node: SemanticNode, context: BuildContext) -> OpaquePointer? {
        if let switchRow = switchStyledRow(in: node) {
            return omni_adw_switch_row_new(switchRow.title, switchRow.isOn ? 1 : 0, Int32(switchRow.actionID))
        }
        switch node.kind {
        case .toggle(let actionID, _, let isOn):
            return omni_adw_switch_row_new(accessibleLabel(for: node), isOn ? 1 : 0, Int32(actionID))
        case .disabledToggle(let label, let isOn):
            guard let row = omni_adw_switch_row_new(label, isOn ? 1 : 0, 0) else { return nil }
            omni_adw_node_set_sensitive(row, 0)
            return row
        case .textField(let actionID, let placeholder, let text, _, _, let isSecure):
            let title = placeholder.isEmpty ? "Text" : placeholder
            let input = isSecure
                ? omni_adw_secure_entry_new(placeholder, text, Int32(actionID))
                : omni_adw_entry_new(placeholder, text, Int32(actionID))
            return settingsRow(title: title, value: "", suffix: input, enabled: true)
        case .disabledTextField(let placeholder, let text, let isSecure):
            let title = placeholder.isEmpty ? "Text" : placeholder
            let input = isSecure
                ? omni_adw_secure_entry_new(placeholder, text, 0)
                : omni_adw_entry_new(placeholder, text, 0)
            return settingsRow(title: title, value: "", suffix: input, enabled: false)
        case .menu:
            return settingsRow(title: settingsTitle(for: node), value: "", suffix: build(node, context: context), enabled: true)
        case .disabledMenu(let title, let value):
            let suffix = omni_adw_button_new(value.isEmpty ? title : value, 0)
            return settingsRow(title: title.isEmpty ? "Menu" : title, value: "", suffix: suffix, enabled: false)
        default:
            return build(node, context: context)
        }
    }

    private struct SwitchStyledSettingsRow {
        var title: String
        var isOn: Bool
        var actionID: Int
    }

    private static func switchStyledRow(in node: SemanticNode) -> SwitchStyledSettingsRow? {
        switch node.kind {
        case .tapTarget(let actionID, _):
            guard let isOn = switchGlyphState(in: node) else { return nil }
            let title = strippedSwitchTitle(from: accessibleLabel(for: node))
            return SwitchStyledSettingsRow(
                title: title.isEmpty ? "Toggle" : title,
                isOn: isOn,
                actionID: actionID
            )
        case .modifier(let modifier):
            guard settingsRowModifierAllowsControlDescent(modifier),
                  node.children.count == 1,
                  let child = node.children.first else { return nil }
            return switchStyledRow(in: child)
        default:
            return nil
        }
    }

    private static func settingsRowModifierAllowsControlDescent(_ modifier: SemanticModifier) -> Bool {
        switch modifier {
        case .foreground, .background, .font, .padding, .opacity, .frame,
             .accessibilityLabel, .accessibilityIdentifier, .accessibilityValue,
             .accessibilityHint, .help, .noOp:
            return true
        case .offset, .clip, .shadow, .badge, .glass, .crt, .contextMenu, .dragSource:
            return false
        }
    }

    private static func switchGlyphState(in node: SemanticNode) -> Bool? {
        switch node.kind {
        case .text(let text):
            if text.contains("[━━●]") { return true }
            if text.contains("[○━━]") { return false }
            return nil
        default:
            for child in node.children {
                if let state = switchGlyphState(in: child) {
                    return state
                }
            }
            return nil
        }
    }

    private static func strippedSwitchTitle(from label: String) -> String {
        let title = label
            .replacingOccurrences(of: "[━━●]", with: "")
            .replacingOccurrences(of: "[○━━]", with: "")
            .replacingOccurrences(of: "  ", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if title.hasPrefix("> ") {
            return String(title.dropFirst(2)).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return title
    }

    private static func settingsRow(title: String, value: String, suffix: OpaquePointer?, enabled: Bool) -> OpaquePointer? {
        guard let row = omni_adw_action_row_new(title, value) else { return nil }
        if let suffix {
            omni_adw_node_append(row, suffix)
        }
        if !enabled {
            omni_adw_node_set_sensitive(row, 0)
        }
        return row
    }

    private static func settingsTitle(for node: SemanticNode) -> String {
        switch node.kind {
        case .menu(_, let title, _, _):
            return title.isEmpty ? accessibleLabel(for: node) : title
        default:
            return accessibleLabel(for: node)
        }
    }

    private static func wrapInScroll(_ child: OpaquePointer, axis: SemanticAxis, offset: Int) -> OpaquePointer? {
        guard let scrollNode = omni_adw_scroll_new(axis == .vertical ? 1 : 0, Double(offset)) else {
            return child
        }
        omni_adw_node_append(scrollNode, child)
        return scrollNode
    }

    private struct SimpleListRow {
        let label: String
        let actionID: Int?
        let depth: Int
        let fontSize: Double?
        let fontWeight: String?
        let fontItalic: Bool
        let foregroundCSSClass: String?
        let isPlainText: Bool
        let symbol: String?
        var hasSymbolPrefix: Bool { symbol != nil }
    }

    private struct SimpleList {
        let rows: [SimpleListRow]
        let scroll: (axis: SemanticAxis, offset: Int)?

        var shouldUseCompactRenderer: Bool {
            if rows.count >= 128 { return true }
            if rows.allSatisfy(\.isPlainText) { return true }
            // Keep short menus at natural row height just like longer directories.
            if rows.allSatisfy({ $0.isPlainText || $0.hasSymbolPrefix }) { return true }
            let plainTextRows = rows.filter(\.isPlainText).count
            if rows.count >= 8 && plainTextRows >= max(3, rows.count / 3) {
                return true
            }
            let symbolRows = rows.filter(\.hasSymbolPrefix).count
            return rows.count >= 8 && symbolRows >= max(3, rows.count / 2)
        }
    }

    private static func simpleListRows(from children: [SemanticNode]) -> SimpleList? {
        guard children.count == 1, let scroll = children.first, case .scroll(let axis, _, let offset) = scroll.kind else {
            guard let rows = simpleRows(in: children) else { return nil }
            return SimpleList(rows: rows, scroll: nil)
        }
        guard let rows = simpleRows(in: scroll.children) else { return nil }
        return SimpleList(rows: rows, scroll: (axis: axis, offset: offset))
    }

    private static func simpleRows(in nodes: [SemanticNode]) -> [SimpleListRow]? {
        var rows: [SimpleListRow] = []

        func contentChildren(of node: SemanticNode) -> [SemanticNode] {
            node.children.filter { child in
                switch child.kind {
                case .empty, .spacer, .divider, .drawingIsland:
                    return false
                default:
                    return true
                }
            }
        }

        func rawText(in node: SemanticNode) -> String {
            var parts: [String] = []
            func visit(_ current: SemanticNode) {
                if case .text(let text) = current.kind {
                    parts.append(text)
                }
                for child in current.children {
                    visit(child)
                }
            }
            visit(node)
            return parts.joined(separator: " ")
        }

        func firstImageSymbol(in node: SemanticNode) -> String? {
            if case .image(let imageName) = node.kind {
                return imageName
            }
            for child in node.children {
                if let symbol = firstImageSymbol(in: child) {
                    return symbol
                }
            }
            return nil
        }

        func containsTextNode(_ node: SemanticNode) -> Bool {
            if case .text = node.kind {
                return true
            }
            return node.children.contains(where: containsTextNode)
        }

        func rowLabel(from node: SemanticNode) -> String {
            let raw = rawText(in: node)
            if !raw.isEmpty {
                if firstButtonActionID(in: node) == nil && firstImageSymbol(in: node) == nil {
                    return raw
                }
                if raw.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    return raw
                }
                let trimmedRaw = raw.trimmingCharacters(in: .whitespacesAndNewlines)
                if !trimmedRaw.isEmpty {
                    return trimmedRaw
                }
            }
            let label = accessibleLabel(for: node).trimmingCharacters(in: .whitespacesAndNewlines)
            if label == "Action", containsTextNode(node) {
                return " "
            }
            return label == "Action" ? "" : label
        }

        func leadingWhitespaceDepth(in node: SemanticNode) -> Int {
            switch node.kind {
            case .text(let text):
                guard text.allSatisfy({ $0 == " " || $0 == "\t" }) else { return 0 }
                return max(0, text.reduce(0) { $0 + ($1 == "\t" ? 2 : 1) } / 2)
            case .button, .tapTarget, .stack(axis: .horizontal, _), .modifier, .group:
                return node.children.map(leadingWhitespaceDepth(in:)).max() ?? 0
            default:
                return 0
            }
        }

        func firstButtonActionID(in node: SemanticNode) -> Int? {
            if case .button(let actionID, _) = node.kind {
                return actionID
            }
            if case .tapTarget(let actionID, _) = node.kind {
                return actionID
            }
            for child in node.children {
                if let actionID = firstButtonActionID(in: child) {
                    return actionID
                }
            }
            return nil
        }

        func rowFont(in node: SemanticNode) -> (size: Double?, weight: String?, italic: Bool) {
            var maxSize: Double?
            var selectedWeight: String?
            var selectedWeightRank = -1
            var italic = false

            func weightRank(_ weight: String?) -> Int {
                switch weight?.lowercased() {
                case "ultralight": return 0
                case "thin": return 1
                case "light": return 2
                case "regular": return 3
                case "medium": return 4
                case "semibold": return 5
                case "bold": return 6
                case "heavy": return 7
                case "black": return 8
                default: return -1
                }
            }

            func visit(_ current: SemanticNode) {
                if case .modifier(.font(let size, let weight, _, let isItalic)) = current.kind {
                    if let size, size > (maxSize ?? 0) {
                        maxSize = size
                    }
                    let rank = weightRank(weight)
                    if rank > selectedWeightRank {
                        selectedWeightRank = rank
                        selectedWeight = weight
                    }
                    italic = italic || isItalic
                }
                for child in current.children {
                    visit(child)
                }
            }

            visit(node)
            return (maxSize, selectedWeight, italic)
        }

        func isPlainTextRow(_ node: SemanticNode) -> Bool {
            switch node.kind {
            case .text:
                return true
            case .modifier(let modifier):
                guard modifierAllowsLayoutDescent(modifier) else { return false }
                return node.children.allSatisfy(isPlainTextRow)
            case .group, .stack(axis: .vertical, _), .container(.lazyVStack):
                return node.children.allSatisfy(isPlainTextRow)
            default:
                return false
            }
        }

        func appendRow(label: String, actionID: Int?, depth: Int, node: SemanticNode, inheritedForeground: String?) {
            let font = rowFont(in: node)
            rows.append(SimpleListRow(
                label: label,
                actionID: actionID,
                depth: depth,
                fontSize: font.size,
                fontWeight: font.weight,
                fontItalic: font.italic,
                foregroundCSSClass: foregroundCSSClass(in: node) ?? inheritedForeground,
                isPlainText: actionID == nil && isPlainTextRow(node),
                symbol: firstImageSymbol(in: node)
            ))
        }

        func containsMultiTapTarget(_ node: SemanticNode) -> Bool {
            if case .tapTarget(_, let tapCount) = node.kind, tapCount > 1 {
                return true
            }
            return node.children.contains(where: containsMultiTapTarget)
        }

        func appendRows(from node: SemanticNode, inheritedForeground: String? = nil) -> Bool {
            switch node.kind {
            case .scroll:
                for child in contentChildren(of: node) {
                    if !appendRows(from: child, inheritedForeground: inheritedForeground) { return false }
                }
                return true
            case .container(.list):
                return false
            case .stack(axis: .vertical, _), .group, .container(.lazyVStack):
                for child in node.children {
                    if !appendRows(from: child, inheritedForeground: inheritedForeground) { return false }
                }
                return true
            case .modifier:
                if case .modifier(.contextMenu) = node.kind {
                    return false
                }
                let nextForeground: String?
                if case .modifier(.foreground(let color)) = node.kind {
                    nextForeground = colorCSSClass(prefix: "omni-fg", color: color)
                } else {
                    nextForeground = inheritedForeground
                }
                let children = contentChildren(of: node)
                guard !children.isEmpty else { return true }
                if case .modifier(.font) = node.kind, children.count == 1, let child = children.first {
                    switch child.kind {
                    case .text, .button, .tapTarget, .stack(axis: .horizontal, _), .zstack:
                        let label = rowLabel(from: node)
                        if label.isEmpty { return false }
                        appendRow(label: label, actionID: firstButtonActionID(in: node), depth: leadingWhitespaceDepth(in: node), node: node, inheritedForeground: nextForeground)
                        return true
                    default:
                        break
                    }
                }
                if children.count == 1, let child = children.first {
                    return appendRows(from: child, inheritedForeground: nextForeground)
                }
                for child in children {
                    if !appendRows(from: child, inheritedForeground: nextForeground) { return false }
                }
                return true
            case .divider, .empty, .spacer, .drawingIsland:
                return true
            case .text(let text):
                appendRow(label: text, actionID: nil, depth: 0, node: node, inheritedForeground: inheritedForeground)
                return true
            case .button(let actionID, _):
                let label = rowLabel(from: node)
                if label.isEmpty { return false }
                appendRow(label: label, actionID: actionID, depth: leadingWhitespaceDepth(in: node), node: node, inheritedForeground: inheritedForeground)
                return true
            case .tapTarget(let actionID, let tapCount):
                if tapCount > 1 { return false }
                let label = rowLabel(from: node)
                if label.isEmpty { return false }
                appendRow(label: label, actionID: actionID, depth: leadingWhitespaceDepth(in: node), node: node, inheritedForeground: inheritedForeground)
                return true
            case .stack(axis: .horizontal, _), .zstack:
                if containsMultiTapTarget(node) { return false }
                let label = rowLabel(from: node)
                if label.isEmpty { return false }
                appendRow(label: label, actionID: firstButtonActionID(in: node), depth: leadingWhitespaceDepth(in: node), node: node, inheritedForeground: inheritedForeground)
                return true
            default:
                return false
            }
        }

        for node in nodes {
            if !appendRows(from: node) { return nil }
        }
        return rows.isEmpty ? nil : rows
    }

    private static func isEmptyListContent(_ nodes: [SemanticNode]) -> Bool {
        nodes.allSatisfy(isEmptyListNode)
    }

    private static func isEmptyListNode(_ node: SemanticNode) -> Bool {
        switch node.kind {
        case .empty, .divider:
            return true
        case .group, .zstack, .stack, .scroll, .modifier:
            return node.children.allSatisfy(isEmptyListNode)
        case .container(.lazyVStack), .container(.list):
            return node.children.allSatisfy(isEmptyListNode)
        default:
            return false
        }
    }

    private static func formRows(from children: [SemanticNode]) -> [SemanticNode] {
        guard children.count == 1, let first = children.first else { return children }
        switch first.kind {
        case .stack(axis: .vertical, _), .group:
            return first.children
        case .modifier, .scroll:
            return formRows(from: first.children)
        default:
            return children
        }
    }

    private static func navigationSplitContainer(children: [SemanticNode]) -> OpaquePointer? {
        guard let parent = omni_adw_split_new() else { return nil }
        guard let columns = navigationSplitColumns(from: children) else {
            for child in children {
                if let built = build(child, context: .normal) {
                    omni_adw_node_append(parent, built)
                }
            }
            return parent
        }

        if let sidebar = build(columns.sidebar, context: .sidebar) {
            omni_adw_node_append(parent, sidebar)
        }
        if let detail = container(vertical: true, spacing: 6, children: columns.detail, context: .normal) {
            omni_adw_node_append(parent, detail)
        }
        return parent
    }

    private static func navigationSplitColumns(from children: [SemanticNode]) -> (sidebar: SemanticNode, detail: [SemanticNode])? {
        guard children.count == 1, let splitRoot = children.first else { return nil }
        guard case .stack(let axis, _) = splitRoot.kind, axis == .horizontal else { return nil }
        let meaningfulChildren = splitRoot.children.filter { child in
            if case .text("│") = child.kind {
                return false
            }
            return true
        }
        guard let sidebar = meaningfulChildren.first else { return nil }
        let detail = Array(meaningfulChildren.dropFirst())
        guard !detail.isEmpty else { return nil }
        return (sidebar, detail)
    }

    private static func metadataLabel(for node: SemanticNode) -> String {
        switch node.kind {
        case .text(let text):
            return text
        case .image(let text):
            return _terminalSymbolString(text)
        case .webContent(_, _, let url, let label, let description):
            return label ?? description ?? url
        case .button, .tapTarget, .toggle:
            return accessibleLabel(for: node)
        case .textField(_, let placeholder, let text, _, _, let isSecure):
            if isSecure {
                return text.isEmpty ? placeholder : String(repeating: "•", count: text.count)
            }
            return text.isEmpty ? placeholder : text
        case .textEditor(_, let text, _, _):
            return text.isEmpty ? "Text editor" : text
        case .menu(_, let title, let value, _):
            return value.isEmpty ? title : "\(title): \(value)"
        case .disabledButton(let label):
            return label
        case .disabledToggle(let label, _):
            return label
        case .disabledTextField(let placeholder, let text, let isSecure):
            if isSecure {
                return text.isEmpty ? placeholder : String(repeating: "•", count: text.count)
            }
            return text.isEmpty ? placeholder : text
        case .disabledMenu(let title, let value):
            return value.isEmpty ? title : "\(title): \(value)"
        case .progress(let label, let fraction):
            return progressLabel(label: label, fraction: fraction)
        case .slider(let label, let value, _, _, _, _, _, _):
            return label.isEmpty ? "Slider \(value)" : "\(label) \(value)"
        case .stepper(let label, let value, _, _):
            let prefix = label.isEmpty ? "Stepper" : label
            return value.map { "\(prefix) \($0)" } ?? prefix
        case .datePicker(let label, let value, _, _, _, _):
            let prefix = label.isEmpty ? "Date" : label
            return "\(prefix): \(value)"
        case .colorPicker(let label, let value, _, _):
            let prefix = label.isEmpty ? "Color" : label
            return "\(prefix): \(value)"
        case .labeledContent(let label, let value):
            return value.isEmpty ? label : "\(label): \(value)"
        case .disclosureGroup(let label, let isExpanded, _):
            return "\(label.isEmpty ? "Details" : label) \(isExpanded ? "expanded" : "collapsed")"
        case .groupBox(let label):
            return label.isEmpty ? "Group" : label
        case .contentUnavailable(let title, let description):
            return description.map { "\(title): \($0)" } ?? title
        case .section(let header, let footer):
            if !header.isEmpty { return header }
            if !footer.isEmpty { return footer }
            return "Section"
        case .drawingIsland(let kind):
            return "OmniUI \(kind)"
        case .container(let role):
            return role.rawValue
        case .modifier(let modifier):
            if case .accessibilityLabel(let label) = modifier {
                return label
            }
            if case .accessibilityIdentifier = modifier {
                // Identifiers locate controls for automation. Keep the native
                // accessible name supplied by the control or its explicit label.
                return ""
            }
            return ""
        case .scroll(let axis, _, _):
            return axis == .vertical ? "vertical scroll view" : "horizontal scroll view"
        case .empty, .group, .stack, .flowLayout, .zstack, .spacer, .divider:
            return ""
        default:
            return accessibleLabel(for: node)
        }
    }

    private static func accessibleLabel(for node: SemanticNode) -> String {
        AdwaitaReconciliation.accessibleLabel(for: node)
    }

    private static func progressLabel(label: String, fraction: Double?) -> String {
        let prefix = label.isEmpty ? "Progress" : label
        guard let fraction else { return prefix }
        return "\(prefix) \(Int((max(0, min(1, fraction)) * 100).rounded()))%"
    }
}
