import CAdwaita
import Foundation
import OmniUICore
#if canImport(AppKit)
import AppKit
#endif

private func adwaitaActionID(matchingVisibleText label: String, in node: SemanticNode) -> Int? {
    switch node.kind {
    case .button(let actionID, _), .tapTarget(let actionID, _), .toggle(let actionID, _, _):
        let accessibleLabel = AdwaitaReconciliation.accessibleLabel(for: node).trimmingCharacters(in: .whitespacesAndNewlines)
        if accessibleLabel == label || adwaitaVisibleText(in: node).contains(label) {
            return actionID
        }
    case .menu(let actionID, let title, let value, _):
        if title == label || value == label {
            return actionID
        }
    case .textField(let actionID, let placeholder, let text, _, _, _):
        if placeholder == label || text == label {
            return actionID
        }
    case .textEditor(let actionID, let text, _, _):
        if text == label {
            return actionID
        }
    case .slider(let title, _, _, _, _, let setActionID, let decrementActionID, let incrementActionID):
        if title == label {
            return setActionID ?? incrementActionID ?? decrementActionID
        }
    case .stepper(let title, _, let decrementActionID, let incrementActionID):
        if title == label {
            return incrementActionID ?? decrementActionID
        }
    case .datePicker(let title, _, _, let setActionID, let decrementActionID, let incrementActionID):
        if title == label {
            return setActionID ?? incrementActionID ?? decrementActionID
        }
    default:
        break
    }
    for child in node.children {
        if let actionID = adwaitaActionID(matchingVisibleText: label, in: child) {
            return actionID
        }
    }
    return nil
}

func adwaitaVisibleText(in node: SemanticNode) -> [String] {
    var values: [String] = []
    switch node.kind {
    case .text(let value), .image(let value), .disabledButton(let value):
        values.append(value)
    case .textField(_, let placeholder, let text, _, _, _),
         .disabledTextField(let placeholder, let text, _):
        values.append(placeholder)
        values.append(text)
    case .textEditor(_, let text, _, _):
        values.append(text)
    case .menu(_, let title, let value, _),
         .disabledMenu(let title, let value):
        values.append(title)
        values.append(value)
    case .disabledToggle(let label, _),
         .progress(let label, _),
         .slider(let label, _, _, _, _, _, _, _),
         .stepper(let label, _, _, _),
         .datePicker(let label, _, _, _, _, _),
         .segmentedControl(let label, _):
        values.append(label)
    case .webContent(_, _, let url, let label, let description):
        values.append(url)
        if let label { values.append(label) }
        if let description { values.append(description) }
    default:
        break
    }
    for child in node.children {
        values.append(contentsOf: adwaitaVisibleText(in: child))
    }
    return values.filter { !$0.isEmpty }
}

private func adwaitaTextInput(matchingVisibleText label: String, in node: SemanticNode) -> (actionID: Int, text: String)? {
    switch node.kind {
    case .textField(let actionID, let placeholder, let text, _, _, _):
        if placeholder == label || text == label {
            return (actionID, text)
        }
    case .textEditor(let actionID, let text, _, _):
        if text == label {
            return (actionID, text)
        }
    default:
        break
    }
    for child in node.children {
        if let match = adwaitaTextInput(matchingVisibleText: label, in: child) {
            return match
        }
    }
    return nil
}

private func adwaitaTextInput(matchingVisibleText label: String, box: CallbackBox) -> (actionID: Int, text: String)? {
    let roots = [
        box.previousSettingsRoot,
        box.previousCommandRoot,
        box.previousModalRoot,
        box.previousSnapshot?.root,
    ]
    for root in roots {
        guard let root,
              let match = adwaitaTextInput(matchingVisibleText: label, in: root) else {
            continue
        }
        return match
    }
    return nil
}

@MainActor
private func replaceAdwaitaText(actionID rawID: Int, previous: String, next: String, box: CallbackBox) {
    if rawID >= adwaitaSettingsActionOffset {
        let settingsRawID = rawID - adwaitaSettingsActionOffset
        _ = box.settingsRuntime.focusByRawActionID(settingsRawID)
        box.settingsRuntime.replaceTextForRawActionID(settingsRawID, previous: previous, next: next)
        box.runtime._markDirtyFromExternalResource()
    } else if rawID >= adwaitaCommandActionOffset {
        let commandRawID = rawID - adwaitaCommandActionOffset
        _ = box.commandRuntime.focusByRawActionID(commandRawID)
        box.commandRuntime.replaceTextForRawActionID(commandRawID, previous: previous, next: next)
        box.runtime._markDirtyFromExternalResource()
    } else {
        _ = box.runtime.focusByRawActionID(rawID)
        box.runtime.replaceTextForRawActionID(rawID, previous: previous, next: next)
    }
    box.textValuesByActionID[rawID] = next
}

private func adwaitaPickerOptionActionID(title: String, option: String, in node: SemanticNode) -> Int? {
    if case .menu(_, let menuTitle, _, _) = node.kind,
       menuTitle == title {
        return adwaitaActionID(matchingVisibleText: option, in: node)
    }
    if !title.isEmpty,
       adwaitaVisibleText(in: node).contains(title),
       let actionID = adwaitaMenuOptionActionID(option: option, in: node) {
        return actionID
    }
    for child in node.children {
        if let actionID = adwaitaPickerOptionActionID(title: title, option: option, in: child) {
            return actionID
        }
    }
    return nil
}

private func adwaitaMenuOptionActionID(option: String, in node: SemanticNode) -> Int? {
    if case .menu = node.kind {
        return adwaitaActionID(matchingVisibleText: option, in: node)
    }
    for child in node.children {
        if let actionID = adwaitaMenuOptionActionID(option: option, in: child) {
            return actionID
        }
    }
    return nil
}

private func adwaitaPickerOptionActionID(title: String, option: String, box: CallbackBox) -> Int? {
    let roots = [
        box.previousSettingsRoot,
        box.previousCommandRoot,
        box.previousModalRoot,
        box.previousSnapshot?.root,
    ]
    for root in roots {
        guard let root,
              let actionID = adwaitaPickerOptionActionID(title: title, option: option, in: root) else {
            continue
        }
        return actionID
    }
    return nil
}

private func adwaitaContextMenuActionID(target: String, item: String, in node: SemanticNode) -> Int? {
    if case .modifier(.contextMenu(let items)) = node.kind,
       adwaitaVisibleText(in: node).contains(target),
       let match = items.first(where: { $0.label == item }) {
        return match.actionID
    }
    for child in node.children {
        if let actionID = adwaitaContextMenuActionID(target: target, item: item, in: child) {
            return actionID
        }
    }
    return nil
}

private func adwaitaContextMenuActionID(target: String, item: String, box: CallbackBox) -> Int? {
    let roots = [
        box.previousSettingsRoot,
        box.previousCommandRoot,
        box.previousModalRoot,
        box.previousSnapshot?.root,
    ]
    for root in roots {
        guard let root,
              let actionID = adwaitaContextMenuActionID(target: target, item: item, in: root) else {
            continue
        }
        return actionID
    }
    return nil
}

@MainActor
func runAdwaitaAutomationIfRequested(box: CallbackBox, rerender: @MainActor @escaping () -> Void) {
    if runAdwaitaAutomationSequenceIfRequested(box: box, rerender: rerender) {
        dumpAdwaitaAutomationPasteboardIfRequested()
        return
    }
    scheduleAdwaitaAutomationSequenceRetriesIfNeeded(box: box, rerender: rerender)
    guard let raw = ProcessInfo.processInfo.environment["OMNIUI_ADWAITA_AUTOMATION_ACTIONS"],
          !raw.isEmpty else {
        runAdwaitaLabelAutomationIfRequested(box: box, rerender: rerender)
        runAdwaitaPickerAutomationIfRequested(box: box, rerender: rerender)
        runAdwaitaContextMenuAutomationIfRequested(box: box, rerender: rerender)
        runAdwaitaTextAutomationIfRequested(box: box, rerender: rerender)
        dumpAdwaitaAutomationPasteboardIfRequested()
        return
    }
    let separators = CharacterSet(charactersIn: ", \n\t")
    let actionIDs = raw
        .components(separatedBy: separators)
        .compactMap { Int($0.trimmingCharacters(in: .whitespacesAndNewlines)) }
    if !actionIDs.isEmpty {
        for actionID in actionIDs {
            invokeAdwaitaRawAction(actionID, box: box)
            rerender()
        }
    }
    runAdwaitaLabelAutomationIfRequested(box: box, rerender: rerender)
    runAdwaitaPickerAutomationIfRequested(box: box, rerender: rerender)
    runAdwaitaContextMenuAutomationIfRequested(box: box, rerender: rerender)
    runAdwaitaTextAutomationIfRequested(box: box, rerender: rerender)
    dumpAdwaitaAutomationPasteboardIfRequested()
}

func configureAdwaitaSettingsOnLaunchIfRequested(_ appHandle: OpaquePointer) {
    guard ProcessInfo.processInfo.environment["OMNIUI_ADWAITA_PRESENT_SETTINGS"] == "1" else {
        return
    }
    omni_adw_app_present_settings_on_activate(appHandle, 1)
}

@discardableResult
@MainActor
private func runAdwaitaAutomationSequenceIfRequested(box: CallbackBox, rerender: @MainActor () -> Void) -> Bool {
    guard !box.didCompleteAutomationSequence else { return true }
    guard let raw = ProcessInfo.processInfo.environment["OMNIUI_ADWAITA_AUTOMATION_SEQUENCE"],
          !raw.isEmpty else {
        return false
    }
    let steps = raw
        .components(separatedBy: CharacterSet.newlines)
        .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
        .filter { !$0.isEmpty }
    guard !steps.isEmpty else { return false }
    for step in steps {
        if let rawAction = step.droppingAdwaitaAutomationPrefix("action:"),
           let actionID = Int(rawAction.trimmingCharacters(in: .whitespacesAndNewlines)) {
            invokeAdwaitaRawAction(actionID, box: box)
            rerender()
            continue
        }
        if let label = step.droppingAdwaitaAutomationPrefix("label:") {
            guard invokeAdwaitaLabel(label.trimmingCharacters(in: .whitespacesAndNewlines), box: box) else {
                return false
            }
            rerender()
            continue
        }
        if let assignment = step.droppingAdwaitaAutomationPrefix("picker:"),
           let parsed = parseAdwaitaAutomationAssignment(assignment, trimValue: true),
           let actionID = adwaitaPickerOptionActionID(title: parsed.key, option: parsed.value, box: box) {
            invokeAdwaitaRawAction(actionID, box: box)
            rerender()
            continue
        }
        if let assignment = step.droppingAdwaitaAutomationPrefix("context:"),
           let parsed = parseAdwaitaAutomationAssignment(assignment, trimValue: true),
           let actionID = adwaitaContextMenuActionID(target: parsed.key, item: parsed.value, box: box) {
            invokeAdwaitaRawAction(actionID, box: box)
            rerender()
            continue
        }
        if let assignment = step.droppingAdwaitaAutomationPrefix("text:"),
           let parsed = parseAdwaitaAutomationAssignment(assignment, trimValue: false),
           let match = adwaitaTextInput(matchingVisibleText: parsed.key, box: box) {
            let previous = box.textValuesByActionID[match.actionID] ?? match.text
            replaceAdwaitaText(actionID: match.actionID, previous: previous, next: parsed.value, box: box)
            rerender()
            continue
        }
        return false
    }
    box.didCompleteAutomationSequence = true
    return true
}

@MainActor
private func scheduleAdwaitaAutomationSequenceRetriesIfNeeded(box: CallbackBox, rerender: @MainActor @escaping () -> Void) {
    guard ProcessInfo.processInfo.environment["OMNIUI_ADWAITA_AUTOMATION_SEQUENCE"]?.isEmpty == false else {
        return
    }
    let delays: [UInt64] = [100_000_000, 300_000_000, 700_000_000, 1_200_000_000]
    for delay in delays {
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: delay)
            guard !box.didCompleteAutomationSequence else { return }
            if runAdwaitaAutomationSequenceIfRequested(box: box, rerender: rerender) {
                dumpAdwaitaAutomationPasteboardIfRequested()
            }
        }
    }
}

private func parseAdwaitaAutomationAssignment(_ line: String, trimValue: Bool) -> (key: String, value: String)? {
    guard let separator = line.firstIndex(of: "=") else { return nil }
    let key = String(line[..<separator]).trimmingCharacters(in: .whitespacesAndNewlines)
    var value = String(line[line.index(after: separator)...])
    if trimValue {
        value = value.trimmingCharacters(in: .whitespacesAndNewlines)
    }
    guard !key.isEmpty else { return nil }
    return (key, value)
}

private extension String {
    func droppingAdwaitaAutomationPrefix(_ prefix: String) -> String? {
        guard hasPrefix(prefix) else { return nil }
        return String(dropFirst(prefix.count))
    }
}

private func dumpAdwaitaAutomationPasteboardIfRequested() {
    guard let path = ProcessInfo.processInfo.environment["OMNIUI_ADWAITA_AUTOMATION_PASTEBOARD_DUMP"],
          !path.isEmpty else {
        return
    }
    #if canImport(AppKit)
    let value = NSPasteboard.general.string(forType: .string) ?? ""
    try? value.write(toFile: path, atomically: true, encoding: .utf8)
    #else
    try? "".write(toFile: path, atomically: true, encoding: .utf8)
    #endif
}

@MainActor
private func runAdwaitaLabelAutomationIfRequested(box: CallbackBox, rerender: @MainActor () -> Void) {
    guard let raw = ProcessInfo.processInfo.environment["OMNIUI_ADWAITA_AUTOMATION_LABELS"],
          !raw.isEmpty else {
        return
    }
    let labels = raw
        .components(separatedBy: CharacterSet.newlines)
        .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
        .filter { !$0.isEmpty }
    guard !labels.isEmpty else { return }
    for label in labels {
        if invokeAdwaitaLabel(label, box: box) {
            rerender()
        }
    }
}

@discardableResult
@MainActor
func invokeAdwaitaLabel(_ label: String, box: CallbackBox) -> Bool {
    let toolbarActionID = box.previousToolbar?.actions.first { $0.label == label }?.actionID
    let settingsActionID = box.previousSettingsRoot.flatMap {
        adwaitaActionID(matchingVisibleText: label, in: $0)
    }
    let commandActionID = box.previousCommandRoot.flatMap {
        adwaitaActionID(matchingVisibleText: label, in: $0)
    }
    let modalActionID = box.previousModalRoot.flatMap {
        adwaitaActionID(matchingVisibleText: label, in: $0)
    }
    let rootActionID = box.previousSnapshot.map { adwaitaActionID(matchingVisibleText: label, in: $0.root) } ?? nil
    guard let actionID = toolbarActionID ?? settingsActionID ?? commandActionID ?? modalActionID ?? rootActionID else {
        return false
    }
    invokeAdwaitaRawAction(actionID, box: box)
    return true
}

@MainActor
private func runAdwaitaPickerAutomationIfRequested(box: CallbackBox, rerender: @MainActor () -> Void) {
    guard let raw = ProcessInfo.processInfo.environment["OMNIUI_ADWAITA_AUTOMATION_PICKERS"],
          !raw.isEmpty else {
        return
    }
    let selections = raw
        .components(separatedBy: CharacterSet.newlines)
        .compactMap { line -> (title: String, option: String)? in
            guard let separator = line.firstIndex(of: "=") else { return nil }
            let title = String(line[..<separator]).trimmingCharacters(in: .whitespacesAndNewlines)
            let option = String(line[line.index(after: separator)...]).trimmingCharacters(in: .whitespacesAndNewlines)
            guard !title.isEmpty, !option.isEmpty else { return nil }
            return (title, option)
        }
    guard !selections.isEmpty else { return }
    for selection in selections {
        guard let actionID = adwaitaPickerOptionActionID(title: selection.title, option: selection.option, box: box) else {
            continue
        }
        invokeAdwaitaRawAction(actionID, box: box)
        rerender()
    }
}

@MainActor
private func runAdwaitaContextMenuAutomationIfRequested(box: CallbackBox, rerender: @MainActor () -> Void) {
    guard let raw = ProcessInfo.processInfo.environment["OMNIUI_ADWAITA_AUTOMATION_CONTEXT_MENUS"],
          !raw.isEmpty else {
        return
    }
    let selections = raw
        .components(separatedBy: CharacterSet.newlines)
        .compactMap { line -> (target: String, item: String)? in
            guard let separator = line.firstIndex(of: "=") else { return nil }
            let target = String(line[..<separator]).trimmingCharacters(in: .whitespacesAndNewlines)
            let item = String(line[line.index(after: separator)...]).trimmingCharacters(in: .whitespacesAndNewlines)
            guard !target.isEmpty, !item.isEmpty else { return nil }
            return (target, item)
        }
    guard !selections.isEmpty else { return }
    for selection in selections {
        guard let actionID = adwaitaContextMenuActionID(target: selection.target, item: selection.item, box: box) else {
            continue
        }
        invokeAdwaitaRawAction(actionID, box: box)
        rerender()
    }
}

@MainActor
private func runAdwaitaTextAutomationIfRequested(box: CallbackBox, rerender: @MainActor () -> Void) {
    guard let raw = ProcessInfo.processInfo.environment["OMNIUI_ADWAITA_AUTOMATION_TEXT"],
          !raw.isEmpty else {
        return
    }
    let assignments = raw
        .components(separatedBy: CharacterSet.newlines)
        .compactMap { line -> (label: String, value: String)? in
            guard let separator = line.firstIndex(of: "=") else { return nil }
            let label = String(line[..<separator]).trimmingCharacters(in: .whitespacesAndNewlines)
            let value = String(line[line.index(after: separator)...])
            guard !label.isEmpty else { return nil }
            return (label, value)
        }
    guard !assignments.isEmpty else { return }
    for assignment in assignments {
        guard let match = adwaitaTextInput(matchingVisibleText: assignment.label, box: box) else {
            continue
        }
        let previous = box.textValuesByActionID[match.actionID] ?? match.text
        replaceAdwaitaText(actionID: match.actionID, previous: previous, next: assignment.value, box: box)
        rerender()
    }
}
