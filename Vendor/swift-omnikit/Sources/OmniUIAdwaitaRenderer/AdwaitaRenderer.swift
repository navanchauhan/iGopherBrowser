import CAdwaita
import Foundation
import OmniUICore
#if canImport(AppKit)
import AppKit
#endif

let adwaitaCommandActionOffset = 1_000_000
let adwaitaSettingsActionOffset = 2_000_000
let adwaitaStatusItemActionOffset = 3_000_000
let adwaitaInternalPresentSettingsActionID = -1001

public enum OmniUIAdwaitaRendererError: Error {
    case unableToCreateApplication
    case unableToCreateNode(String)
}

private enum AdwaitaEnvConfig {
    private static let environment = ProcessInfo.processInfo.environment
    static let renderTrace = environment["OMNIUI_ADWAITA_RENDER_TRACE"] == "1"
    static let dumpSemantic = environment["OMNIUI_ADWAITA_DUMP_SEMANTIC"] == "1"
    static let dumpSemanticEach = environment["OMNIUI_ADWAITA_DUMP_SEMANTIC_EACH"] == "1"
    static let entryTrace: Bool = {
        guard let value = environment["OMNIKIT_ADWAITA_ENTRY_TRACE"],
              !value.isEmpty,
              value != "0",
              value.lowercased() != "false" else {
            return false
        }
        return true
    }()
    static let colorSchemeOverride: ColorScheme? = {
        for key in ["OMNIUI_ADWAITA_COLOR_SCHEME", "OMNIUI_COLOR_SCHEME"] {
            guard let value = environment[key]?.lowercased(), !value.isEmpty else { continue }
            if value.contains("dark") { return .dark }
            if value.contains("light") { return .light }
        }
        if let gtkTheme = environment["GTK_THEME"]?.lowercased(), gtkTheme.contains("dark") {
            return .dark
        }
        return nil
    }()
}

public final class AdwaitaApp<Root: View>: @unchecked Sendable {
    private let appID: String
    private let title: String
    private let root: @MainActor () -> Root
    private let settings: (@MainActor () -> AnyView)?
    private let commands: (@MainActor () -> AnyView)?
    private let runtime = _UIRuntime()
    private let settingsRuntime = _UIRuntime()
    private let commandRuntime = _UIRuntime()
    private let popoverRuntime = _UIRuntime()
    private let size: _Size

    public init(
        appID: String = "dev.omnikit.KitchenSinkAdwaita",
        title: String = "OmniUI Adwaita",
        size: _Size = _Size(width: 120, height: 42),
        settings: (@MainActor () -> AnyView)? = nil,
        commands: (@MainActor () -> AnyView)? = nil,
        @ViewBuilder root: @escaping @MainActor () -> Root
    ) {
        self.appID = appID
        self.title = title
        self.size = size
        self.settings = settings
        self.commands = commands
        self.root = root
    }

    @MainActor
    public func run() async throws {
        _omniAdwaitaRendererEntryTrace("run begin")
        let box = Unmanaged.passRetained(CallbackBox(runtime: runtime, settingsRuntime: settingsRuntime, commandRuntime: commandRuntime, popoverRuntime: popoverRuntime, rerender: {}))
        var cApp: OpaquePointer?
        let callback: omni_adw_action_callback = { actionID, context in
            guard let context else { return }
            let box = Unmanaged<CallbackBox>.fromOpaque(context).takeUnretainedValue()
            let rawID = Int(actionID)
            if rawID == adwaitaInternalPresentSettingsActionID {
                if box.previousSettingsRoot == nil,
                   invokeAdwaitaSettingsFallback(box: box) {
                    box.runtime._markDirtyFromExternalResource()
                    box.rerender()
                    return
                }
                box.settingsRuntime._markDirtyFromExternalResource()
                box.runtime._markDirtyFromExternalResource()
                box.rerender()
                return
            }
            invokeAdwaitaRawAction(rawID, box: box)
            if rawID >= adwaitaSettingsActionOffset {
                box.settingsRuntime._markDirtyFromExternalResource()
            }
            box.runtime._markDirtyFromExternalResource()
            box.rerender()
        }
        let textCallback: omni_adw_text_callback = { actionID, text, context in
            guard let context else { return }
            let box = Unmanaged<CallbackBox>.fromOpaque(context).takeUnretainedValue()
            let rawID = Int(actionID)
            let next = text.map(String.init(cString:)) ?? ""
            if rawID >= adwaitaSettingsActionOffset {
                let settingsRawID = rawID - adwaitaSettingsActionOffset
                if let timestamp = TimeInterval(next), box.settingsRuntime.setDateForRawActionID(settingsRawID, timestamp: timestamp) {
                    box.settingsRuntime._markDirtyFromExternalResource()
                    box.runtime._markDirtyFromExternalResource()
                    box.rerender()
                    return
                }
                if let value = Double(next), box.settingsRuntime.setDoubleForRawActionID(settingsRawID, value: value) {
                    box.settingsRuntime._markDirtyFromExternalResource()
                    box.runtime._markDirtyFromExternalResource()
                    box.rerender()
                    return
                }
                if box.settingsRuntime.setStringForRawActionID(settingsRawID, value: next) {
                    box.settingsRuntime._markDirtyFromExternalResource()
                    box.runtime._markDirtyFromExternalResource()
                    box.rerender()
                    return
                }
                let previous = box.textValuesByActionID[rawID] ?? ""
                _ = box.settingsRuntime.focusByRawActionID(settingsRawID)
                box.settingsRuntime.replaceTextForRawActionID(settingsRawID, previous: previous, next: next)
                box.textValuesByActionID[rawID] = next
                box.settingsRuntime._markDirtyFromExternalResource()
                box.runtime._markDirtyFromExternalResource()
                box.rerender()
                return
            }
            if let timestamp = TimeInterval(next), box.runtime.setDateForRawActionID(rawID, timestamp: timestamp) {
                box.rerender()
                return
            }
            if let value = Double(next), box.runtime.setDoubleForRawActionID(rawID, value: value) {
                box.rerender()
                return
            }
            if box.runtime.setStringForRawActionID(rawID, value: next) {
                box.rerender()
                return
            }
            let previous = box.textValuesByActionID[rawID] ?? ""
            let belongsToPresentedModal = box.previousModalRoot.map {
                AdwaitaNodeBuilder.containsTextAction(rawID, in: $0)
            } ?? false
            _ = box.runtime.focusByRawActionID(rawID)
            box.runtime.replaceTextForRawActionID(rawID, previous: previous, next: next)
            box.textValuesByActionID[rawID] = next
            if !belongsToPresentedModal {
                box.rerender()
            }
        }
        let keyCallback: omni_adw_key_callback = { actionID, keyKind, codepoint, context in
            guard let context else { return }
            let box = Unmanaged<CallbackBox>.fromOpaque(context).takeUnretainedValue()
            let rawID = Int(actionID)
            if rawID >= adwaitaSettingsActionOffset {
                box.settingsRuntime.handleNativeKeyForRawActionID(rawID - adwaitaSettingsActionOffset, keyKind: Int(keyKind), codepoint: codepoint)
                box.settingsRuntime._markDirtyFromExternalResource()
                box.runtime._markDirtyFromExternalResource()
            } else {
                box.runtime.handleNativeKeyForRawActionID(rawID, keyKind: Int(keyKind), codepoint: codepoint)
            }
            box.rerender()
        }
        let focusCallback: omni_adw_focus_callback = { actionID, context in
            guard let context else { return }
            let box = Unmanaged<CallbackBox>.fromOpaque(context).takeUnretainedValue()
            let rawID = Int(actionID)
            let changed: Bool
            if rawID >= adwaitaSettingsActionOffset {
                changed = box.settingsRuntime.focusByRawActionID(rawID - adwaitaSettingsActionOffset)
            } else {
                changed = box.runtime.focusByRawActionID(rawID)
            }
            if changed {
                // Never replace a GtkEntry in its focus-enter callback.
                // The observation loop will draw the new focus state next frame.
                box.runtime._markDirtyFromExternalResource()
            }
        }
        let eventCallback: omni_adw_event_callback = { eventType, x, y, clickCount, modifiers, keyval, codepoint, context in
            guard let context else { return 0 }
            let box = Unmanaged<CallbackBox>.fromOpaque(context).takeUnretainedValue()
            let rawActionID = Int(keyval)
            if eventType == 1 || eventType == 2 || eventType == 5 {
                if eventType == 1, rawActionID > 0 {
                    if rawActionID >= adwaitaStatusItemActionOffset {
                        // Status-item actions do not originate from native drop targets.
                    } else if rawActionID >= adwaitaSettingsActionOffset {
                        box.settingsRuntime._recordNativeActivationPoint(
                            actionID: rawActionID - adwaitaSettingsActionOffset,
                            x: x,
                            y: y
                        )
                    } else if rawActionID >= adwaitaCommandActionOffset {
                        box.commandRuntime._recordNativeActivationPoint(
                            actionID: rawActionID - adwaitaCommandActionOffset,
                            x: x,
                            y: y
                        )
                    } else {
                        box.runtime._recordNativeActivationPoint(actionID: rawActionID, x: x, y: y)
                    }
                }
                let consumedByDrag: Bool
                if rawActionID >= adwaitaSettingsActionOffset {
                    consumedByDrag = box.settingsRuntime._handleNativeDragEvent(
                        actionID: rawActionID - adwaitaSettingsActionOffset,
                        eventType: Int(eventType),
                        x: x,
                        y: y
                    )
                } else {
                    consumedByDrag = box.runtime._handleNativeDragEvent(
                        actionID: rawActionID,
                        eventType: Int(eventType),
                        x: x,
                        y: y
                    )
                }
                if consumedByDrag {
                    box.rerender()
                    return 1
                }
            }
            var consumed = dispatchNativeEventToLocalMonitors(
                eventType: Int(eventType),
                x: x,
                y: y,
                clickCount: Int(clickCount),
                modifiers: modifiers,
                codepoint: codepoint
            )
            // Give local monitors first refusal and leave ordinary typing to GTK.
            if !consumed, eventType == 7,
               let shortcut = adwaitaKeyboardShortcut(modifiers: modifiers, codepoint: codepoint) {
                consumed = box.runtime.invokeKeyboardShortcut(shortcut.key, modifiers: shortcut.modifiers)
            }
            // An unhandled event is still on its way to GTK. Rebuilding
            // here can drop its target before the default handler runs.
            if consumed {
                box.rerender()
            }
            return consumed ? 1 : 0
        }
        let lifecycleCallback: omni_adw_lifecycle_callback = { eventType, _ in
            switch eventType {
            case 1:
                #if os(Linux)
                guard NSApp.applicationShouldTerminateAfterLastWindowClosed() else { return 0 }
                NotificationCenter.default.post(name: NSApplication.willTerminateNotification, object: NSApp)
                return 1
                #else
                return 1
                #endif
            case 2:
                NotificationCenter.default.post(name: NSApplication.willTerminateNotification, object: NSApp)
                return 1
            default:
                return 1
            }
        }

        _omniAdwaitaRendererEntryTrace("run before app_new")
        cApp = omni_adw_app_new(appID, title, callback, textCallback, keyCallback, focusCallback, box.toOpaque())
        _omniAdwaitaRendererEntryTrace("run after app_new")
        guard let cApp else {
            box.release()
            throw OmniUIAdwaitaRendererError.unableToCreateApplication
        }
        omni_adw_app_set_event_callback(cApp, eventCallback)
        omni_adw_app_set_lifecycle_callback(cApp, lifecycleCallback)
        let appHandle = cApp
        #if os(Linux)
        let appHandleBits = UInt(bitPattern: appHandle)
        _omniSetApplicationActivationHandler {
            if let handle = OpaquePointer(bitPattern: appHandleBits) {
                omni_adw_app_present_main_window(handle)
            }
        }
        _omniSetCursorHandler { cursorName in
            guard let handle = OpaquePointer(bitPattern: appHandleBits) else { return }
            if let cursorName {
                cursorName.withCString { pointer in
                    omni_adw_app_set_cursor(handle, pointer)
                }
            } else {
                omni_adw_app_set_cursor(handle, nil)
            }
        }
        #endif
        defer {
            #if os(Linux)
            _omniSetApplicationActivationHandler(nil)
            _omniSetCursorHandler(nil)
            #endif
        }
        runtime.setDefaultOpenURLAction(OpenURLAction { url in
            url.absoluteString.withCString { value in
                omni_adw_app_share_url(appHandle, value)
            }
            return .handled
        })
        runtime.setDefaultShareURLAction(OpenURLAction { url in
            url.absoluteString.withCString { value in
                omni_adw_app_share_url(appHandle, value)
            }
            return .handled
        })
        runtime.setDefaultOpenSettingsAction(OpenSettingsAction {
            omni_adw_app_present_settings(appHandle)
        })
        let windowSize = nativeWindowSize(for: size)
        let renderSize = semanticRenderSize(for: size)
        omni_adw_app_set_default_size(cApp, Int32(windowSize.width), Int32(windowSize.height))
        var initialPreferredColorScheme: ColorScheme?
        if let settings {
            let snapshot = settingsRuntime.semanticSnapshot(settings(), size: renderSize)
            initialPreferredColorScheme = settingsRuntime.lastPreferredColorScheme
            let settingsRoot = AdwaitaNodeBuilder.offsetActionIDs(in: snapshot.root, by: adwaitaSettingsActionOffset)
            box.takeUnretainedValue().previousSettingsRoot = settingsRoot
            AdwaitaSemanticDumper.dumpIfRequested(settingsRoot, section: "SETTINGS")
            if let node = AdwaitaNodeBuilder.build(settingsRoot) {
                omni_adw_app_set_settings(cApp, node)
            }
        }
        if let commands {
            let snapshot = commandRuntime.semanticSnapshot(commands(), size: renderSize)
            let commandRoot = AdwaitaNodeBuilder.offsetActionIDs(in: snapshot.root, by: adwaitaCommandActionOffset)
            box.takeUnretainedValue().previousCommandRoot = commandRoot
            AdwaitaSemanticDumper.dumpIfRequested(commandRoot, section: "COMMANDS")
            if let node = AdwaitaNodeBuilder.build(commandRoot) {
                omni_adw_app_set_commands(cApp, node)
            }
        }
        #if os(Linux) || os(macOS)
        if initialPreferredColorScheme != nil {
            syncPreferredColorScheme(initialPreferredColorScheme)
        }
        #endif
        defer {
            omni_adw_app_free(cApp)
            box.release()
        }

        let rerender: @MainActor () -> Void = { [runtime, settingsRuntime, popoverRuntime, root, settings, renderSize] in
            let callbackBox = box.takeUnretainedValue()
            callbackBox.cancelPendingIdleRender()
            let traceRenders = AdwaitaEnvConfig.renderTrace
            if traceRenders {
                print("OmniUI Adwaita rerender: begin")
            }
            var activePreferredColorScheme = settingsRuntime.lastPreferredColorScheme
            if let settings, settingsRuntime.renderInvalidationReason(size: renderSize) != nil {
                let settingsSnapshot = settingsRuntime.semanticSnapshot(settings(), size: renderSize)
                activePreferredColorScheme = settingsRuntime.lastPreferredColorScheme
                let settingsRoot = AdwaitaNodeBuilder.offsetActionIDs(in: settingsSnapshot.root, by: adwaitaSettingsActionOffset)
                callbackBox.previousSettingsRoot = settingsRoot
                AdwaitaSemanticDumper.dumpIfRequested(settingsRoot, section: "SETTINGS")
                if let node = AdwaitaNodeBuilder.build(settingsRoot) {
                    omni_adw_app_set_settings(cApp, node)
                }
            }
            let snapshot = runtime.semanticSnapshot(root(), size: renderSize)
            activePreferredColorScheme = runtime.lastPreferredColorScheme ?? activePreferredColorScheme
            if traceRenders {
                print("OmniUI Adwaita rerender: semantic snapshot ready")
            }
            #if os(Linux) || os(macOS)
            if !callbackBox.hasAppliedColorScheme || callbackBox.lastPreferredColorScheme != activePreferredColorScheme {
                syncPreferredColorScheme(activePreferredColorScheme)
                callbackBox.lastPreferredColorScheme = activePreferredColorScheme
                callbackBox.hasAppliedColorScheme = true
            }
            if callbackBox.lastWindowTint != runtime.lastWindowTint {
                callbackBox.lastWindowTint = runtime.lastWindowTint
                omni_adw_set_accent_color(runtime.lastWindowTint.flatMap(AdwaitaNodeBuilder.accentCSS))
            }
            #endif
            AdwaitaSemanticDumper.dumpIfRequested(snapshot.root, section: "RAW")
            let presentation = AdwaitaPresentationExtractor.extract(from: snapshot.root)
            AdwaitaSemanticDumper.dumpToolbarIfRequested(presentation.toolbar)
            let displaySnapshot = SemanticSnapshot(
                root: presentation.root,
                size: snapshot.size,
                focusedActionID: snapshot.focusedActionID,
                activeMenu: snapshot.activeMenu,
                activePicker: snapshot.activePicker,
                activeTextField: snapshot.activeTextField
            )
            AdwaitaSemanticDumper.dumpIfRequested(displaySnapshot.root, section: "MAIN")
            // Keep the native controls, focus and hover transitions intact during edits.
            if callbackBox.previousToolbar != presentation.toolbar {
                let headerTitle = presentation.toolbar.title ?? self.title
                headerTitle.withCString { omni_adw_app_set_header_title(cApp, $0) }
                syncNativeHeaderEntry(presentation.toolbar.entry, app: cApp)
                callbackBox.previousToolbar = presentation.toolbar
            }
            let allHeaderActions = combinedNativeHeaderActions(presentation.toolbar.actions)
            let headerReady = omni_adw_app_is_active(cApp) != 0
            if !headerReady || callbackBox.previousSyncedHeaderActions != allHeaderActions {
                syncNativeHeaderActions(allHeaderActions, app: cApp)
                if headerReady {
                    callbackBox.previousSyncedHeaderActions = allHeaderActions
                }
            }
            let previousModalRoot = callbackBox.previousModalRoot
            let transientPresentation = presentation.modal ?? appKitTransientPresentation(runtime: popoverRuntime, size: renderSize)
            if let transientPresentation {
                AdwaitaSemanticDumper.dumpIfRequested(transientPresentation, section: "MODAL")
            }
            let changes = callbackBox.previousSnapshot.map {
                SemanticDiff.changes(from: $0, to: displaySnapshot)
            } ?? []
            if traceRenders {
                print("OmniUI Adwaita rerender: changes=\(changes.count)")
            }
            callbackBox.lastChanges = changes
            if changes.isEmpty, callbackBox.previousSnapshot != nil {
                if previousModalRoot != nil || transientPresentation != nil {
                    callbackBox.textValuesByActionID = adwaitaTextValues(box: callbackBox, displayRoot: displaySnapshot.root, modalRoot: transientPresentation)
                    if let entry = presentation.toolbar.entry {
                        callbackBox.textValuesByActionID[entry.actionID] = entry.text
                    }
                    syncNativePresentation(transientPresentation, previous: previousModalRoot, focusedActionID: displaySnapshot.focusedActionID, app: cApp)
                    callbackBox.previousModalRoot = transientPresentation
                }
                callbackBox.previousSnapshot = displaySnapshot
                return
            }
            callbackBox.textValuesByActionID = adwaitaTextValues(box: callbackBox, displayRoot: displaySnapshot.root, modalRoot: transientPresentation)
            if let entry = presentation.toolbar.entry {
                callbackBox.textValuesByActionID[entry.actionID] = entry.text
            }
            if !changes.isEmpty, let previous = callbackBox.previousSnapshot,
               AdwaitaNodeBuilder.applyLeafUpdates(changes: changes, previous: previous.root, root: displaySnapshot.root, app: cApp) {
                syncNativePresentation(transientPresentation, previous: previousModalRoot, focusedActionID: displaySnapshot.focusedActionID, app: cApp)
                callbackBox.previousModalRoot = transientPresentation
                callbackBox.previousSnapshot = displaySnapshot
                return
            }
            if
                !changes.isEmpty,
                let previousSnapshot = callbackBox.previousSnapshot,
                AdwaitaNodeBuilder.applyStructuralReplacement(
                    changes: changes,
                    previous: previousSnapshot.root,
                    next: displaySnapshot.root,
                    focusedActionID: displaySnapshot.focusedActionID,
                    app: cApp
                )
            {
                syncNativePresentation(transientPresentation, previous: previousModalRoot, focusedActionID: displaySnapshot.focusedActionID, app: cApp)
                callbackBox.previousModalRoot = transientPresentation
                callbackBox.previousSnapshot = displaySnapshot
                return
            }
            guard let node = AdwaitaNodeBuilder.build(displaySnapshot.root) else { return }
            omni_adw_app_set_root_focused(cApp, node, Int32(displaySnapshot.focusedActionID ?? 0))
            syncNativePresentation(transientPresentation, previous: previousModalRoot, focusedActionID: displaySnapshot.focusedActionID, app: cApp)
            callbackBox.previousModalRoot = transientPresentation
            callbackBox.previousSnapshot = displaySnapshot
            if traceRenders {
                print("OmniUI Adwaita rerender: full root set")
            }
        }
        let callbackBoxRef = box.takeUnretainedValue()
        callbackBoxRef.rerender = {
            scheduleAdwaitaRender(rerender)
        }
        let idleRenderCallback: omni_adw_tick_callback = { context in
            guard let context else { return }
            let callbackBox = Unmanaged<CallbackBox>.fromOpaque(context).takeUnretainedValue()
            callbackBox.markIdleRenderFired()
            MainActor.assumeIsolated {
                callbackBox.rerender()
            }
        }
        let scheduleCoalescedRender: @Sendable () -> Void = { [appHandleBits = UInt(bitPattern: appHandle), boxOpaque = UInt(bitPattern: box.toOpaque())] in
            guard let handle = OpaquePointer(bitPattern: appHandleBits),
                  let rawBox = UnsafeMutableRawPointer(bitPattern: boxOpaque) else { return }
            let callbackBox = Unmanaged<CallbackBox>.fromOpaque(rawBox).takeUnretainedValue()
            callbackBox.scheduleIdleRender(app: handle, callback: idleRenderCallback, context: rawBox)
        }
        runtime._onDirty = scheduleCoalescedRender
        settingsRuntime._onDirty = scheduleCoalescedRender
        popoverRuntime._onDirty = scheduleCoalescedRender
        defer {
            runtime._onDirty = nil
            settingsRuntime._onDirty = nil
            popoverRuntime._onDirty = nil
            callbackBoxRef.cancelPendingIdleRender()
        }
        #if os(Linux) || os(macOS)
        _omniSetAppearanceChangeHandler { [runtime, settingsRuntime, commandRuntime, popoverRuntime, box] scheme in
            let nativeScheme = nativeColorSchemeName(preferredScheme: scheme)
            nativeScheme.withCString { omni_adw_set_color_scheme($0) }
            Task { @MainActor in
                box.takeUnretainedValue().hasAppliedColorScheme = false
                runtime._markDirtyFromExternalResource()
                settingsRuntime._markDirtyFromExternalResource()
                commandRuntime._markDirtyFromExternalResource()
                popoverRuntime._markDirtyFromExternalResource()
                scheduleCoalescedRender()
            }
        }
        defer {
            _omniSetAppearanceChangeHandler(nil)
        }
        #endif
        let remoteDocumentObserver = NotificationCenter.default.addObserver(
            forName: _OmniRemoteDocumentRegistry.didUpdateNotification,
            object: nil,
            queue: nil
        ) { [runtime] _ in
            Task { @MainActor in
                runtime._markDirtyFromExternalResource()
                scheduleCoalescedRender()
            }
        }
        defer {
            NotificationCenter.default.removeObserver(remoteDocumentObserver)
        }
        let userDefaultsObserver = NotificationCenter.default.addObserver(
            forName: UserDefaults.didChangeNotification,
            object: nil,
            queue: nil
        ) { [runtime, settingsRuntime, commandRuntime, popoverRuntime] _ in
            Task { @MainActor in
                runtime._markDirtyFromExternalResource()
                settingsRuntime._markDirtyFromExternalResource()
                commandRuntime._markDirtyFromExternalResource()
                popoverRuntime._markDirtyFromExternalResource()
                scheduleCoalescedRender()
            }
        }
        defer {
            NotificationCenter.default.removeObserver(userDefaultsObserver)
        }
        #if os(Linux)
        let statusItemObserver = NotificationCenter.default.addObserver(
            forName: NSStatusBar.didChangeStatusItemsNotification,
            object: nil,
            queue: nil
        ) { [runtime] _ in
            Task { @MainActor in
                runtime._markDirtyFromExternalResource()
                scheduleCoalescedRender()
            }
        }
        defer {
            NotificationCenter.default.removeObserver(statusItemObserver)
        }
        let popoverObserver = NotificationCenter.default.addObserver(
            forName: NSPopover.didChangePopoverNotification,
            object: nil,
            queue: nil
        ) { [popoverRuntime] _ in
            Task { @MainActor in
                popoverRuntime._markDirtyFromExternalResource()
                scheduleCoalescedRender()
            }
        }
        defer {
            NotificationCenter.default.removeObserver(popoverObserver)
        }
        let menuObserver = NotificationCenter.default.addObserver(
            forName: NSMenu.didChangeActiveMenuNotification,
            object: nil,
            queue: nil
        ) { [popoverRuntime] _ in
            Task { @MainActor in
                popoverRuntime._markDirtyFromExternalResource()
                scheduleCoalescedRender()
            }
        }
        defer {
            NotificationCenter.default.removeObserver(menuObserver)
        }
        #endif
        _omniAdwaitaRendererEntryTrace("run initial rerender")
        rerender()
        configureAdwaitaSettingsOnLaunchIfRequested(appHandle)
        runAdwaitaAutomationIfRequested(box: box.takeUnretainedValue(), rerender: rerender)
        _omniAdwaitaRendererEntryTrace("run before gtk")
        let observationRenderLoop = Task { @MainActor [runtime, renderSize] in
            let traceRenders = AdwaitaEnvConfig.renderTrace
            var remoteDocumentVersion = _OmniRemoteDocumentRegistry.version
            while !Task.isCancelled {
                let sleepDuration: UInt64 = runtime._hasActiveAnimations ? 16_000_000 : 250_000_000
                try? await Task.sleep(nanoseconds: sleepDuration)
                guard !Task.isCancelled else { return }
                let hadActiveAnimations = runtime._hasActiveAnimations
                if hadActiveAnimations {
                    _ = runtime._tickAnimations()
                }
                let latestRemoteDocumentVersion = _OmniRemoteDocumentRegistry.version
                let hadRemoteDocumentUpdate = latestRemoteDocumentVersion != remoteDocumentVersion
                if hadRemoteDocumentUpdate {
                    remoteDocumentVersion = latestRemoteDocumentVersion
                    runtime._markDirtyFromExternalResource()
                }
                let invalidationReason = runtime.renderInvalidationReason(size: renderSize)
                if hadActiveAnimations || invalidationReason != nil || hadRemoteDocumentUpdate {
                    if traceRenders {
                        let reason = hadRemoteDocumentUpdate ? "remote-document" : (hadActiveAnimations ? "animation" : (invalidationReason ?? "unknown"))
                        print("OmniUI Adwaita render invalidation: \(reason)")
                    }
                    rerender()
                }
            }
        }
        defer {
            observationRenderLoop.cancel()
        }

        let mainRunLoopTick: omni_adw_tick_callback = { _ in
            _ = RunLoop.main.run(mode: .default, before: Date.distantPast)
        }
        let mainRunLoopTickSource = omni_adw_app_add_tick_callback(cApp, 16, mainRunLoopTick, nil)
        defer {
            omni_adw_app_remove_tick_callback(mainRunLoopTickSource)
        }

        #if os(Linux)
        let pasteboard = OmniUICore.NSPasteboard.general
        let previousClipboard = pasteboard.desktopClipboard
        pasteboard.desktopClipboard = .init(
            write: { omni_adw_clipboard_set_text($0) != 0 },
            isLocal: { omni_adw_clipboard_is_local() != 0 }
        )
        defer { pasteboard.desktopClipboard = previousClipboard }
        #endif
        let argc: Int32 = 0
        _ = omni_adw_app_run(cApp, argc, nil)
        _omniAdwaitaRendererEntryTrace("run after gtk")
    }
}

private func syncPreferredColorScheme(_ scheme: ColorScheme?) {
#if os(Linux) || os(macOS)
    _omniSetPreferredColorScheme(scheme)
#endif
    let nativeScheme = nativeColorSchemeName(preferredScheme: scheme)
    nativeScheme.withCString { omni_adw_set_color_scheme($0) }
}

private func nativeColorSchemeName(preferredScheme scheme: ColorScheme?) -> String {
    #if os(Linux) || os(macOS)
    let currentAppearance = _omniCurrentAppearanceColorScheme()
    #else
    let currentAppearance: ColorScheme? = nil
    #endif
    switch scheme ?? currentAppearance ?? environmentColorSchemeOverride() {
    case .some(.light):
        return "light"
    case .some(.dark):
        return "dark"
    case .none:
        return "system"
    }
}

private func environmentColorSchemeOverride() -> ColorScheme? {
    AdwaitaEnvConfig.colorSchemeOverride
}

private func scheduleAdwaitaRender(_ render: @MainActor @escaping () -> Void) {
    #if os(Linux)
    if Thread.isMainThread {
        MainActor.assumeIsolated {
            render()
        }
        return
    }
    #endif
    Task { @MainActor in
        render()
    }
}

@MainActor
private enum AdwaitaSemanticDumper {
    private static var didDumpSections = Set<String>()

    static func dumpIfRequested(_ root: SemanticNode, section: String = "MAIN") {
        let dumpEveryFrame = AdwaitaEnvConfig.dumpSemanticEach
        guard AdwaitaEnvConfig.dumpSemantic || dumpEveryFrame else {
            return
        }
        guard dumpEveryFrame || didDumpSections.insert(section).inserted else {
            return
        }
        write("OMNIUI_ADWAITA_SEMANTIC_BEGIN \(section)")
        dump(root, depth: 0)
        write("OMNIUI_ADWAITA_SEMANTIC_END \(section)")
    }

    static func dumpToolbarIfRequested(_ toolbar: AdwaitaHeaderToolbar, section: String = "TOOLBAR") {
        let dumpEveryFrame = AdwaitaEnvConfig.dumpSemanticEach
        guard AdwaitaEnvConfig.dumpSemantic || dumpEveryFrame else {
            return
        }
        guard dumpEveryFrame || didDumpSections.insert(section).inserted else {
            return
        }
        write("OMNIUI_ADWAITA_SEMANTIC_BEGIN \(section)")
        if let title = toolbar.title {
            write("  title \(String(reflecting: title))")
        }
        if let entry = toolbar.entry {
            write(
                "  entry(actionID: \(entry.actionID), placeholder: \(String(reflecting: entry.placeholder)), text: \(String(reflecting: entry.text)))"
            )
        }
        for action in toolbar.actions {
            write(
                "  action(actionID: \(action.actionID), placement: \(action.placement), segmented: \(action.isSegmented), selected: \(action.isSelected), label: \(String(reflecting: action.label)))"
            )
        }
        write("OMNIUI_ADWAITA_SEMANTIC_END \(section)")
    }

    private static func dump(_ node: SemanticNode, depth: Int) {
        let indent = String(repeating: "  ", count: depth)
        write("\(indent)\(node.id) \(String(describing: node.kind))")
        for child in node.children {
            dump(child, depth: depth + 1)
        }
    }

    private static func write(_ line: String) {
        FileHandle.standardError.write(Data((line + "\n").utf8))
    }
}

public extension AdwaitaApp where Root == AnyView {
    @MainActor
    convenience init<S: Scene>(
        appID: String = "dev.omnikit.KitchenSinkAdwaita",
        title: String = "OmniUI Adwaita",
        size: _Size = _Size(width: 120, height: 42),
        scene: S
    ) {
        let resolvedSize = _scenePreferredSize(scene).map {
            _Size(width: max(1, Int($0.width.rounded())), height: max(1, Int($0.height.rounded())))
        } ?? size
        let sceneSettings = _sceneSettingsView(scene)
        let sceneCommands = _sceneCommandsView(scene)
        let settingsProvider: (@MainActor () -> AnyView)?
        if let sceneSettings {
            settingsProvider = { sceneSettings }
        } else {
            settingsProvider = nil
        }
        let commandsProvider: (@MainActor () -> AnyView)?
        if let sceneCommands {
            commandsProvider = { sceneCommands }
        } else {
            commandsProvider = nil
        }
        self.init(
            appID: appID,
            title: title,
            size: resolvedSize,
            settings: settingsProvider,
            commands: commandsProvider
        ) {
            _sceneRootView(scene) ?? AnyView(Text("Empty Scene"))
        }
    }

    @MainActor
    convenience init<A: App>(
        appID: String = "dev.omnikit.KitchenSinkAdwaita",
        title: String = "OmniUI Adwaita",
        size: _Size = _Size(width: 120, height: 42),
        _ appType: A.Type
    ) {
        self.init(appID: appID, title: title, size: size, scene: A.init().body)
    }
}

private func nativeWindowSize(for size: _Size) -> (width: Int, height: Int) {
    let width = size.width <= 240 ? size.width * 9 : size.width
    let height = size.height <= 120 ? size.height * 18 : size.height
    return (max(320, width), max(240, height))
}

private func semanticRenderSize(for size: _Size) -> _Size {
    _Size(
        width: size.width > 240 ? max(1, size.width / 9) : size.width,
        height: size.height > 120 ? max(1, size.height / 18) : size.height
    )
}

public extension App {
    @MainActor
    static func adwaitaMain(
        appID: String = "dev.omnikit.OmniUIAdwaita",
        title: String = "OmniUI Adwaita",
        size: _Size = _Size(width: 120, height: 42)
    ) async throws {
        _omniAdwaitaRendererEntryTrace("adwaitaMain begin app=\(String(reflecting: Self.self))")
        // The app may open its model container as soon as it is created.
        _OmniApplication.identifier = appID
        try await AdwaitaApp(appID: appID, title: title, size: size, Self.self).run()
        _omniAdwaitaRendererEntryTrace("adwaitaMain end app=\(String(reflecting: Self.self))")
    }
}

private func _omniAdwaitaRendererEntryTrace(_ message: String) {
    guard AdwaitaEnvConfig.entryTrace else {
        return
    }
    FileHandle.standardError.write(Data("[OmniKit Adwaita entry] \(message)\n".utf8))
}

final class CallbackBox: @unchecked Sendable {
    let runtime: _UIRuntime
    let settingsRuntime: _UIRuntime
    let commandRuntime: _UIRuntime
    let popoverRuntime: _UIRuntime
    var rerender: @Sendable () -> Void
    var textValuesByActionID: [Int: String] = [:]
    var previousSnapshot: SemanticSnapshot?
    var previousSettingsRoot: SemanticNode?
    var previousCommandRoot: SemanticNode?
    var previousModalRoot: SemanticNode?
    var previousToolbar: AdwaitaHeaderToolbar?
    var previousSyncedHeaderActions: [AdwaitaHeaderToolbar.Action]?
    var lastPreferredColorScheme: ColorScheme?
    var hasAppliedColorScheme = false
    var lastWindowTint: Color?
    var didCompleteAutomationSequence = false
    var lastChanges: [SemanticChange] = []

    private let idleRenderLock = NSLock()
    private var pendingIdleRenderSource: UInt32 = 0
    private var idleRenderScheduled = false

    init(runtime: _UIRuntime, settingsRuntime: _UIRuntime, commandRuntime: _UIRuntime, popoverRuntime: _UIRuntime, rerender: @escaping @Sendable () -> Void) {
        self.runtime = runtime
        self.settingsRuntime = settingsRuntime
        self.commandRuntime = commandRuntime
        self.popoverRuntime = popoverRuntime
        self.rerender = rerender
    }

    func scheduleIdleRender(app: OpaquePointer, callback: omni_adw_tick_callback, context: UnsafeMutableRawPointer) {
        idleRenderLock.lock()
        if idleRenderScheduled {
            idleRenderLock.unlock()
            return
        }
        idleRenderScheduled = true
        pendingIdleRenderSource = omni_adw_app_schedule_idle(app, callback, context)
        if pendingIdleRenderSource == 0 {
            idleRenderScheduled = false
        }
        idleRenderLock.unlock()
    }

    func markIdleRenderFired() {
        idleRenderLock.lock()
        idleRenderScheduled = false
        pendingIdleRenderSource = 0
        idleRenderLock.unlock()
    }

    func cancelPendingIdleRender() {
        idleRenderLock.lock()
        let source = pendingIdleRenderSource
        pendingIdleRenderSource = 0
        idleRenderScheduled = false
        idleRenderLock.unlock()
        if source != 0 {
            omni_adw_app_remove_tick_callback(source)
        }
    }
}

@MainActor
func invokeAdwaitaRawAction(_ rawID: Int, box: CallbackBox) {
    if rawID >= adwaitaStatusItemActionOffset {
        #if os(Linux)
        NSStatusBar.system.performStatusItem(at: rawID - adwaitaStatusItemActionOffset)
        #endif
    } else if rawID >= adwaitaSettingsActionOffset {
        box.settingsRuntime.invokeActionByRawID(rawID - adwaitaSettingsActionOffset)
        box.settingsRuntime._markDirtyFromExternalResource()
        box.runtime._markDirtyFromExternalResource()
    } else if rawID >= adwaitaCommandActionOffset {
        box.commandRuntime.invokeActionByRawID(rawID - adwaitaCommandActionOffset)
        box.runtime._markDirtyFromExternalResource()
    } else {
        box.runtime.invokeActionByRawID(rawID)
    }
}

@discardableResult
@MainActor
func invokeAdwaitaSettingsFallback(box: CallbackBox) -> Bool {
    for label in ["Settings", "Preferences"] {
        if invokeAdwaitaLabel(label, box: box) {
            return true
        }
    }
    return false
}

private func adwaitaTextValues(box: CallbackBox, displayRoot: SemanticNode, modalRoot: SemanticNode?) -> [Int: String] {
    var values: [Int: String] = [:]
    if let settingsRoot = box.previousSettingsRoot {
        values.merge(AdwaitaNodeBuilder.textValues(in: settingsRoot), uniquingKeysWith: { _, next in next })
    }
    if let commandRoot = box.previousCommandRoot {
        values.merge(AdwaitaNodeBuilder.textValues(in: commandRoot), uniquingKeysWith: { _, next in next })
    }
    if let modalRoot {
        values.merge(AdwaitaNodeBuilder.textValues(in: modalRoot), uniquingKeysWith: { _, next in next })
    }
    values.merge(AdwaitaNodeBuilder.textValues(in: displayRoot), uniquingKeysWith: { _, next in next })
    return values
}

extension Array where Element == String {
    func withCStringArray<R>(_ body: (UnsafeMutablePointer<UnsafePointer<CChar>?>?) -> R) -> R {
        let cStrings = map { strdup($0) }
        var pointers = cStrings.map { pointer -> UnsafePointer<CChar>? in
            guard let pointer else { return nil }
            return UnsafePointer(pointer)
        }
        defer {
            for pointer in cStrings {
                free(pointer)
            }
        }
        return pointers.withUnsafeMutableBufferPointer { buffer in
            body(buffer.baseAddress)
        }
    }
}

// The shim sends compact modifier bits in Meta, Control, Alt, Shift order.
// Normal and shift-only input must remain available to native text controls.
func adwaitaKeyboardShortcut(modifiers: UInt32, codepoint: UInt32) -> KeyboardShortcut? {
    guard modifiers & 0b111 != 0, let scalar = UnicodeScalar(codepoint),
          scalar.value >= 32, scalar.value != 127 else { return nil }
    var flags: EventModifiers = []
    if modifiers & 1 != 0 { flags.insert(.command) }
    if modifiers & 2 != 0 { flags.insert(.control) }
    if modifiers & 4 != 0 { flags.insert(.option) }
    if modifiers & 8 != 0 { flags.insert(.shift) }
    return KeyboardShortcut(KeyEquivalent(String(scalar).lowercased()), modifiers: flags)
}

@discardableResult
@MainActor
private func dispatchNativeEventToLocalMonitors(
    eventType: Int,
    x: Double,
    y: Double,
    clickCount: Int,
    modifiers: UInt32,
    codepoint: UInt32
) -> Bool {
#if os(Linux)
    let event = NSEvent()
    switch eventType {
    case 1:
        event.type = .leftMouseDown
    case 2:
        event.type = .leftMouseUp
    case 3:
        event.type = .rightMouseDown
    case 4:
        event.type = .rightMouseUp
    case 5:
        event.type = .mouseMoved
    case 6:
        event.type = .flagsChanged
    case 7:
        event.type = .keyDown
    case 8:
        event.type = .scrollWheel
    default:
        return false
    }
    if event.type == .scrollWheel {
        event.locationInWindow = NSApp.keyWindow?.mouseLocationOutsideOfEventStream ?? .zero
        event.scrollingDeltaX = x
        event.scrollingDeltaY = y
    } else {
        event.locationInWindow = NSPoint(x: x, y: y)
    }
    event.clickCount = clickCount
    event.modifierFlags = NSEvent._omniMacCompatibleModifierFlags(rawValue: Int(modifiers), eventType: event.type)
    if event.type == .keyDown, let scalar = UnicodeScalar(codepoint), scalar.value >= 32, scalar.value != 127 {
        event.charactersIgnoringModifiers = String(Character(scalar)).lowercased()
    }
    switch event.type {
    case .leftMouseDown, .leftMouseUp, .rightMouseDown, .rightMouseUp, .mouseMoved:
        NSApp.keyWindow?._recordMouseLocation(event.locationInWindow)
    default:
        break
    }
    if NSEvent._deliverLocalMonitors(event) == nil {
        return true
    }
    if event.type == .rightMouseDown {
        return _omniPresentContextMenu(for: event)
    }
    if event.type == .scrollWheel {
        return _omniDispatchScrollWheel(for: event)
    }
    return false
#else
    _ = eventType
    _ = x
    _ = y
    _ = clickCount
    _ = modifiers
    _ = codepoint
    return false
#endif
}
