//
//  BrowserView.swift
//  iGopherBrowser
//
//  Created by Navan Chauhan on 12/16/23.
//

import GopherHelpers
import SwiftData
import SwiftUI
import TelemetryDeck
#if os(macOS)
import AppKit
#endif
#if canImport(UIKit)
import UIKit
#endif

func openURL(url: URL) {
    #if os(macOS)
        NSWorkspace.shared.open(url)
    #elseif canImport(UIKit)
        UIApplication.shared.open(url)
    #elseif os(Linux)
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/xdg-open")
        process.arguments = [url.absoluteString]
        try? process.run()
    #endif
}

#if canImport(UIKit)
    extension View {
        func hideKeyboard() {
            UIApplication.shared.sendAction(
                #selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
        }
    }
#endif

struct BrowserView: View {
    @Environment(\.modelContext) private var modelContext

    @AppStorage("homeURL") var homeURL: URL = URL(string: "gopher://gopher.navan.dev:70/")!
    @AppStorage("accentColour", store: .standard) var accentColour: Color = .blue
    #if os(Linux)
    @AppStorage("linkColour", store: .standard) var linkColour: Color = .blue
    #else
    @AppStorage("linkColour", store: .standard) var linkColour: Color = .white
    #endif
    @AppStorage("shareThroughProxy", store: .standard) var shareThroughProxy: Bool = true
    @AppStorage("crtMode") var crtMode: Bool = false
    @AppStorage("crtScanlines") private var crtScanlines = true
    @AppStorage("crtVignette") private var crtVignette = true
    @AppStorage("crtPhosphorColor") var crtPhosphorColorRaw: String = CRTPhosphorColor.green.rawValue
    @AppStorage("hasFinishedFirstRunTips") var hasFinishedFirstRunTips: Bool = false
    @AppStorage("lastSeenWhatsNewVersion") var lastSeenWhatsNewVersion: String = ""

    // CRT-aware colors
    private var crtPhosphorColor: Color {
        (CRTPhosphorColor(rawValue: crtPhosphorColorRaw) ?? .green).color
    }

    private var effectiveLinkColor: Color {
        crtMode ? crtPhosphorColor : linkColour
    }

    private var effectiveTextColor: Color {
        crtMode ? crtPhosphorColor : .primary
    }

    @State var homeURLString = "gopher://gopher.navan.dev:70/"

    @State private var session = BrowserSession()

    @Binding public var hosts: [GopherNode]
    @Binding var selectedNode: GopherNode?

    @MainActor
    init(hosts: Binding<[GopherNode]>, selectedNode: Binding<GopherNode?>) {
        self.init(hosts: hosts, selectedNode: selectedNode, session: BrowserSession())
    }

    @MainActor
    init(
        hosts: Binding<[GopherNode]>,
        selectedNode: Binding<GopherNode?>,
        session: BrowserSession
    ) {
        self._hosts = hosts
        self._selectedNode = selectedNode
        self._session = State(initialValue: session)
    }

    @State private var searchText: String = ""
    @State private var showSearchInput = false
    @State var selectedSearchItem: Int?

    @State private var sidebarFile: GopherNode?
    @State private var sessionNode: GopherNode?
    @State private var showPreferences = false
    @State private var showBookmarks = false
    @State private var showAddBookmark = false

    @Namespace var topID
    @State private var scrollToTop: Bool = false

    @State private var showHomeTooltip: Bool = false
    @State private var didApplyScreenshotLaunchState = false
    @State private var didLoadInitialHome = false

    @FocusState private var isURLFocused: Bool
    @State private var listWidth: CGFloat = 0
    @State private var topInset: CGFloat = 0
    #if os(iOS)
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    #endif

    // Find in page
    @State private var showFindInPage = false
    @FocusState private var isFindFocused: Bool

    private let homeTooltipMessage = "Tap Home to visit your first Gopherhole."

    private var currentHost: String {
        session.currentLocation?.host ?? ""
    }

    #if os(iOS)
    private var shareURL: URL {
        (session.currentLocation ?? GopherLocation(session.urlText)).shareURL(throughProxy: shareThroughProxy)
    }
    #endif

    private var currentPort: Int {
        session.currentLocation?.port ?? 70
    }

    private var currentSelector: String {
        session.currentLocation?.selector ?? ""
    }

    var body: some View {
        @Bindable var session = session

        NavigationStack {
            VStack(spacing: 0) {
                VStack(spacing: 0) {
                    if session.isLoading && session.items.isEmpty {
                        BrowserLoadingState()
                    } else if let errorMessage = session.errorMessage, session.items.isEmpty {
                        BrowserErrorState(message: errorMessage) {
                            performGopherRequest(clearForward: false)
                        }
                    } else if session.items.count >= 1 {
                        ScrollViewReader { proxy in
                            List {
                                ForEach(Array(session.items.enumerated()), id: \.offset) { idx, item in
                                    GopherItemRow(
                                        item: item,
                                        linkColor: effectiveLinkColor,
                                        textColor: effectiveTextColor,
                                        crtMode: crtMode,
                                        index: idx,
                                        layout: session.layout,
                                        availableWidth: listWidth,
                                        openDirectory: { item in
                                            performGopherRequest(
                                                host: item.host, port: item.port,
                                                selector: item.selector)
                                            #if canImport(UIKit)
                                                hideKeyboard()
                                            #endif
                                        },
                                        openSearch: { _ in
                                            #if canImport(UIKit)
                                                hideKeyboard()
                                            #endif
                                            self.selectedSearchItem = idx
                                            self.showSearchInput = true
                                        },
                                        openExternalURL: { openLink($0) },
                                        openSession: { open($0) }
                                    )
                                    .id(idx)
                                    .listRowBackground(rowBackgroundColor(for: idx))
                                }
                            }
                            .listStyle(.plain)
                            #if !os(Linux)
                            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { listWidth = $0 }
                            // iPhone Duo has no status bar above the page, so keep the first
                            // line away from the rounded corners.
                            .onGeometryChange(for: CGFloat.self) { $0.safeAreaInsets.top } action: { topInset = $0 }
                            .contentMargins(.top, max(0, 16 - topInset), for: .scrollContent)
                            #endif
                            .environment(\.defaultMinListRowHeight, 0)
                            .scrollContentBackground(crtMode ? .hidden : .automatic)
                            .background(crtMode ? Color.clear : Color.clear)
                            .clipShape(.rect(cornerRadius: 10))
                            .onChange(of: scrollToTop) { _, _ in
                                // TODO: Cleanup
                                proxy.scrollTo(0, anchor: .top)
                            }
                            .onChange(of: selectedSearchItem) { _, newValue in
                                if newValue != nil {
                                    self.showSearchInput = true
                                }
                            }
                            .onChange(of: session.currentFindIndex) { _, newIndex in
                                if !session.findMatches.isEmpty && newIndex < session.findMatches.count {
                                    withAnimation {
                                        proxy.scrollTo(session.findMatches[newIndex], anchor: .center)
                                    }
                                }
                            }
                            .onChange(of: session.findText) { _, _ in
                                session.currentFindIndex = 0
                                if !session.findMatches.isEmpty {
                                    withAnimation {
                                        proxy.scrollTo(session.findMatches[0], anchor: .center)
                                    }
                                }
                            }
                            .safeAreaInset(edge: .top) {
                                if showFindInPage {
                                    FindInPageBar(
                                        findText: $session.findText,
                                        currentIndex: $session.currentFindIndex,
                                        totalMatches: session.findMatches.count,
                                        isFocused: $isFindFocused,
                                        onDismiss: {
                                            showFindInPage = false
                                            session.findText = ""
                                        }
                                    )
                                }
                            }
                        }
                    } else {
                        ContentUnavailableView {
                            Label("Your Gopher Home", systemImage: "house")
                        } description: {
                            Text("Open your homepage or enter a Gopher address below.")
                        } actions: {
                            Button("Open Home", action: handleHomeTap)
                                .buttonStyle(.borderedProminent)
                        }
                    }
                }
                #if !os(Linux)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background {
                    if crtMode { CRTTheme.screenBackground.ignoresSafeArea() }
                }
                // ContentView's crtEffect draws these on Linux.
                .overlay {
                    if crtMode {
                        if crtScanlines {
                            ScanlineOverlay().allowsHitTesting(false)
                        }
                        if crtVignette {
                            CRTVignette().allowsHitTesting(false)
                        }
                    }
                }
                #endif
                #if os(iOS)
                    BrowserAddressBar(
                        url: $session.urlText,
                        showHomeTooltip: $showHomeTooltip,
                        homeTooltipMessage: homeTooltipMessage,
                        onHomeTooltipAutoDismiss: { dismissHomeTooltip() },
                        onGo: {
                            TelemetryDeck.signal(
                                "applicationClickedGo", parameters: ["gopherURL": "\(session.urlText)"])
                            hideKeyboard()
                            performGopherRequest()
                        }
                    )
                #else
                    macOSToolbarView(
                        url: $session.urlText,
                        isURLFocused: $isURLFocused,
                        homeURL: homeURL,
                        shareThroughProxy: shareThroughProxy,
                        backwardStack: session.backwardStack,
                        canGoBack: session.canGoBack,
                        forwardStack: session.forwardStack,
                        currentHost: currentHost,
                        showAddBookmark: $showAddBookmark,
                        showBookmarks: $showBookmarks,
                        showPreferences: $showPreferences,
                        onGo: {
                            TelemetryDeck.signal(
                                "applicationClickedGo", parameters: ["gopherURL": "\(session.urlText)"])
                            performGopherRequest()
                        },
                        onHome: {
                            handleHomeTap()
                        },
                        onBack: { goBack() },
                        onForward: { goForward() },
                        showHomeTooltip: $showHomeTooltip,
                        homeTooltipMessage: homeTooltipMessage,
                        onHomeTooltipAutoDismiss: { dismissHomeTooltip() }
                    )
                #endif
            }
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            // On iPhone the browser is the root screen, so there is nothing to go back to.
            .navigationBarBackButtonHidden(horizontalSizeClass == .compact)
            .toolbar {
                BrowserToolbar(
                    shareURL: shareURL,
                    canGoBack: session.canGoBack,
                    canGoForward: !session.forwardStack.isEmpty,
                    canBookmark: !currentHost.isEmpty,
                    canFind: !session.items.isEmpty,
                    onBack: { goBack() },
                    onForward: { goForward() },
                    onHome: { handleHomeTap() },
                    onAddBookmark: { showAddBookmark = true },
                    onShowBookmarks: { showBookmarks = true },
                    onFind: { showFindInPage = true },
                    onShowPreferences: { showPreferences = true }
                )
            }
            #endif
        }
        .onChange(of: selectedNode) { _, newValue in
            if let node = newValue {
                selectedNode = nil
                if let item = node.item {
                    open(item)
                } else {
                    performGopherRequest(host: node.host, port: node.port, selector: node.selector)
                }
            }
        }
        .sheet(isPresented: $showSearchInput, onDismiss: {
            // Reset contexts so tapping the same item or deep-link works again
            self.selectedSearchItem = nil
            self.session.searchContext = nil
        }) {
            if let index = selectedSearchItem, session.items.indices.contains(index) {
                let searchItem = session.items[index]
                SearchInputView(
                    host: searchItem.host,
                    port: searchItem.port,
                    selector: searchItem.selector,
                    searchText: $searchText,
                    onSearch: { query in
                        performGopherRequest(
                            host: searchItem.host, port: searchItem.port,
                            selector: "\(searchItem.selector)\t\(query)", type: "7")
                        showSearchInput = false
                    }
                )
            } else if let ctx = session.searchContext {
                SearchInputView(
                    host: ctx.host,
                    port: ctx.port,
                    selector: ctx.selector,
                    searchText: $searchText,
                    onSearch: { query in
                        performGopherRequest(
                            host: ctx.host, port: ctx.port,
                            selector: "\(ctx.selector)\t\(query)", type: "7")
                        showSearchInput = false
                    }
                )
            } else {
                VStack {
                    Text("This search is no longer available.")
                    Button("Dismiss") {
                        self.showSearchInput = false
                    }.onAppear {
                        TelemetryDeck.signal(
                            "applicationSearchError", parameters: ["gopherURL": "\(session.urlText)"]
                        )
                    }
                }
            }
        }
        .sheet(item: $sessionNode) { node in
            if let item = node.item { SessionInfoView(item: item) }
        }
        .sheet(item: $sidebarFile) { node in
            if let item = node.item {
                VStack {
                    HStack {
                        Spacer()
                        Button("Done") { sidebarFile = nil }
                    }
                    FileView(item: item)
                }
                .padding()
                #if !os(iOS)
                .frame(minWidth: 480, minHeight: 360)
                #endif
            }
        }
        .onChange(of: session.searchContext) { _, newValue in
            if newValue != nil {
                searchText = ""
                selectedSearchItem = nil
                showSearchInput = true
            }
        }
        .onOpenURL { gopherURL in
            self.session.urlText = gopherURL.absoluteString
            performGopherRequest()
        }
        .sheet(
            isPresented: $showPreferences,
            onDismiss: {
                #if os(Linux)
                homeURLString = homeURL.absoluteString
                #else
                if let url = URL(string: homeURLString) {
                    self.homeURL = url
                }
                #endif
            }
        ) {
            #if os(macOS)
                SettingsView()
            #else
                SettingsView(homeURL: $homeURL, homeURLString: $homeURLString)
            #endif
        }
        .sheet(isPresented: $showBookmarks) {
            BookmarksHistoryView { host, port, selector in
                performGopherRequest(host: host, port: port, selector: selector)
            }
            #if os(iOS)
            .presentationDetents([.medium, .large])
            .presentationDragIndicator(.automatic)
            #endif
        }
        .sheet(isPresented: $showAddBookmark) {
            AddBookmarkView(
                host: currentHost,
                port: currentPort,
                selector: currentSelector
            )
            #if os(iOS)
            .presentationDetents([.medium])
            .presentationDragIndicator(.automatic)
            #endif
        }
        .tint(accentColour)
        
        .onAppear {
            session.hosts = hosts
            applyScreenshotLaunchStateIfNeeded()
            if !LaunchConfiguration.isUITesting && !didLoadInitialHome {
                didLoadInitialHome = true
                if session.currentLocation == nil && !session.isLoading {
                    completeFirstRunExperience()
                    session.urlText = homeURL.absoluteString
                    performGopherRequest(clearForward: false)
                }
            }
            if !hasFinishedFirstRunTips && !showHomeTooltip {
                withAnimation(.spring()) {
                    showHomeTooltip = true
                }
            }
            #if os(OSX)
            NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
                // Command+F for Find in Page
                if event.modifierFlags.contains(.command) && !event.modifierFlags.contains(.option) && event.charactersIgnoringModifiers == "f" {
                    if !session.items.isEmpty {
                        showFindInPage = true
                    }
                    return nil
                }
                // Option+Command+F for URL focus
                if event.modifierFlags.contains([.option, .command]) && event.charactersIgnoringModifiers == "f" {
                    isURLFocused = true
                    return nil
                }
                // Escape to dismiss find bar or unfocus URL
                if event.keyCode == 53 {
                    if showFindInPage {
                        showFindInPage = false
                        session.findText = ""
                    } else {
                        isURLFocused = false
                    }
                    return nil
                }
                return event
            }
            #endif
        }
        .background {
            // Hidden button for Command+F keyboard shortcut on iOS
            Button("") {
                if !session.items.isEmpty {
                    showFindInPage = true
                }
            }
            .keyboardShortcut("f", modifiers: .command)
            .hidden()
        }
    }
    
    private func goBack() {
        Task {
            let succeeded = await session.goBack()
            syncSessionOutputs()
            if succeeded { saveCurrentLocationToHistory() }
        }
    }
    
    private func goForward() {
        Task {
            let succeeded = await session.goForward()
            syncSessionOutputs()
            if succeeded { saveCurrentLocationToHistory() }
        }
    }

    private func handleHomeTap() {
        if showHomeTooltip {
            withAnimation(.spring()) {
                showHomeTooltip = false
            }
        }
        completeFirstRunExperience()
        TelemetryDeck.signal(
            "applicationClickedHome", parameters: ["gopherURL": "\(session.urlText)"])
        open(GopherLocation(homeURL.absoluteString))
    }

    private func dismissHomeTooltip() {
        if showHomeTooltip {
            withAnimation(.spring()) {
                showHomeTooltip = false
            }
        }
        completeFirstRunExperience()
    }

    private func completeFirstRunExperience() {
        guard !hasFinishedFirstRunTips else { return }
        // ContentView shows What's New when the tips finish, unless this version is already seen.
        lastSeenWhatsNewVersion = WhatsNewConfig.currentVersion
        hasFinishedFirstRunTips = true
    }

    /// Opens a menu item, whatever its type.
    private func open(_ item: GopherItem) {
        if item.selector.hasPrefix("URL:") {
            if let url = URL(string: String(item.selector.dropFirst(4))) { openLink(url) }
            return
        }
        switch item.parsedItemType {
        case .info, .error:
            break
        case .directory:
            performGopherRequest(host: item.host, port: item.port, selector: item.selector)
        case .search:
            session.searchContext = SearchContext(host: item.host, port: item.port, selector: item.selector)
        case .nameserver, .telnet, .tn3270Session:
            sessionNode = GopherNode(host: item.host, port: item.port, selector: item.selector, item: item)
        default:
            sidebarFile = GopherNode(host: item.host, port: item.port, selector: item.selector, item: item)
        }
    }

    private func openLink(_ url: URL) {
        if url.scheme?.lowercased() == "gopher" {
            open(GopherLocation(url.absoluteString))
        } else {
            openURL(url: url)
        }
    }

    private func performGopherRequest(
        host: String = "", port: Int = -1, selector: String = "", type: Character = "1",
        clearForward: Bool = true
    ) {
        if host.isEmpty {
            // Reload the exact page unless the address was edited.
            let current = session.currentLocation
            let isUnchanged = session.urlText == current?.displayString
            open(isUnchanged ? current! : GopherLocation(session.urlText), clearForward: clearForward)
        } else {
            open(GopherLocation(host: host, port: port == -1 ? 70 : port, selector: selector, type: type),
                 clearForward: clearForward)
        }
    }

    private func open(_ location: GopherLocation, clearForward: Bool = true) {
        guard location.type == "1" || location.type == "7" else {
            var item = GopherItem(rawLine: "")
            item.parsedItemType = GopherMenuParser.itemType(String(location.type))
            item.message = location.selector.split(separator: "/").last.map(String.init) ?? location.host
            item.host = location.host
            item.port = location.port
            item.selector = location.selector
            open(item)
            return
        }

        Task {
            let succeeded = await session.load(location, clearForward: clearForward)
            syncSessionOutputs()
            if let errorMessage = session.errorMessage {
                TelemetryDeck.signal(
                    "applicationRequestError",
                    parameters: ["gopherURL": "\(session.urlText)", "errorMessage": errorMessage])
            } else if succeeded {
                saveCurrentLocationToHistory()
                scrollToTop.toggle()
            }
        }
    }
    
    private func rowBackgroundColor(for idx: Int) -> Color? {
        // Find highlight takes priority
        if session.findMatches.contains(idx) {
            if crtMode {
                if session.findMatches.firstIndex(of: idx) == session.currentFindIndex {
                    return crtPhosphorColor.opacity(0.3)
                }
                return crtPhosphorColor.opacity(0.15)
            } else {
                if session.findMatches.firstIndex(of: idx) == session.currentFindIndex {
                    return Color.yellow.opacity(0.5)
                }
                return Color.yellow.opacity(0.2)
            }
        }

        return crtMode ? CRTTheme.screenBackground : nil
    }

    private func syncSessionOutputs() {
        hosts = session.hosts
    }

    private func saveCurrentLocationToHistory() {
        guard let location = session.currentLocation, session.errorMessage == nil else { return }

        let historyItem = HistoryItem(
            title: "\(location.host)\(location.selector)",
            host: location.host,
            port: location.port,
            selector: location.selector
        )
        modelContext.insert(historyItem)
        #if os(Linux)
        BrowserArchive.save(modelContext)
        #endif
    }

    private func applyScreenshotLaunchStateIfNeeded() {
        guard LaunchConfiguration.isUITesting, !didApplyScreenshotLaunchState else { return }
        didApplyScreenshotLaunchState = true

        if LaunchConfiguration.shouldSeedDemoData {
            seedScreenshotData()
        }

        if LaunchConfiguration.shouldAutoLoadHome {
            session.urlText = homeURL.absoluteString
            performGopherRequest(clearForward: false)
        }
    }

    private func seedScreenshotData() {
        let demoBookmarks = [
            Bookmark(title: "Floodgap Gopher Guide", host: "gopher.floodgap.com", port: 70, selector: "/gopher"),
            Bookmark(title: "ASCII Art and Fun", host: "gopher.floodgap.com", port: 70, selector: "/fun"),
            Bookmark(title: "Veronica-2 Search", host: "gopher.floodgap.com", port: 70, selector: "/v2")
        ]

        let demoHistory = [
            HistoryItem(title: "Floodgap Gopher Guide", host: "gopher.floodgap.com", port: 70, selector: "/gopher"),
            HistoryItem(title: "Floodgap Fun Directory", host: "gopher.floodgap.com", port: 70, selector: "/fun"),
            HistoryItem(title: "Latest FloodFeeds", host: "gopher.floodgap.com", port: 70, selector: "/feeds/latest")
        ]

        for bookmark in demoBookmarks {
            modelContext.insert(bookmark)
        }
        for historyItem in demoHistory {
            modelContext.insert(historyItem)
        }
    }

}

/// Telnet sessions and phone books run in other apps, so say where to connect.
struct SessionInfoView: View {
    let item: GopherItem
    @Environment(\.dismiss) private var dismiss

    private var kind: String {
        switch item.parsedItemType {
        case .nameserver: "phone book (CSO) server"
        case .tn3270Session: "tn3270 terminal session"
        default: "telnet session"
        }
    }

    private var address: URL? {
        guard item.parsedItemType != .nameserver else { return nil }
        let scheme = item.parsedItemType == .telnet ? "telnet" : "tn3270"
        return URL(string: "\(scheme)://\(item.host):\(item.port)")
    }

    var body: some View {
        VStack(spacing: 16) {
            Text(item.message).font(.headline)
            Text("This is a \(kind). Connect with another app:")
            Text("\(item.host) port \(String(item.port))")
                .font(.system(.body, design: .monospaced))
                .textSelection(.enabled)
            if !item.selector.isEmpty, item.parsedItemType != .nameserver {
                Text("Log in as \(item.selector)")
            }
            HStack {
                #if !os(iOS)
                if let address {
                    Button("Open") {
                        openURL(url: address)
                        dismiss()
                    }
                }
                #endif
                Button("Done") { dismiss() }
                    .accessibilityIdentifier("session-done-button")
            }
        }
        .padding()
        #if os(iOS)
        .presentationDetents([.medium])
        #endif
    }
}

private struct BrowserLoadingState: View {
    var body: some View {
        Spacer()
        ProgressView("Loading Gopher page")
            .accessibilityIdentifier("browser-loading-state")
        Spacer()
    }
}

struct BrowserErrorState: View {
    let message: String
    let retry: () -> Void

    var body: some View {
        Spacer()
        ContentUnavailableView {
            Label("Unable to Load Page", systemImage: "exclamationmark.triangle")
        } description: {
            Text(message)
        } actions: {
            Button("Retry", action: retry)
                .accessibilityIdentifier("retry-button")
        }
        .accessibilityIdentifier("browser-error-state")
        Spacer()
    }
}

#if os(macOS) || os(visionOS)
struct macOSToolbarView: View {
    @Binding var url: String
    var isURLFocused: FocusState<Bool>.Binding
    let homeURL: URL
    let shareThroughProxy: Bool
    let backwardStack: [GopherLocation]
    let canGoBack: Bool
    let forwardStack: [GopherLocation]
    let currentHost: String
    @Binding var showAddBookmark: Bool
    @Binding var showBookmarks: Bool
    @Binding var showPreferences: Bool
    let onGo: () -> Void
    let onHome: () -> Void
    let onBack: () -> Void
    let onForward: () -> Void
    @Binding var showHomeTooltip: Bool
    let homeTooltipMessage: String
    let onHomeTooltipAutoDismiss: () -> Void

    var body: some View {
        HStack(spacing: 8) {
            navigationButtons
            urlField
            actionButtons
            goButton
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
    }

    @ViewBuilder
    private var navigationButtons: some View {
        LiquidGlassToolbar {
            HStack(spacing: 8) {
                HomeButtonTooltipWrapper(
                    isVisible: $showHomeTooltip,
                    message: homeTooltipMessage,
                    onAutoDismiss: onHomeTooltipAutoDismiss
                ) {
                    Button(action: onHome) {
                        Label("Home", systemImage: "house")
                            .labelStyle(.iconOnly)
                    }
                    .liquidGlassInteractive()
                    .keyboardShortcut("r", modifiers: [.command])
                    .accessibilityIdentifier("home-button")
                }

                Button(action: onBack) {
                    Label("Back", systemImage: "chevron.left")
                        .labelStyle(.iconOnly)
                }
                .liquidGlassInteractive()
                .keyboardShortcut("[", modifiers: [.command])
                .disabled(!canGoBack)
                .accessibilityIdentifier("back-button")

                Button(action: onForward) {
                    Label("Forward", systemImage: "chevron.right")
                        .labelStyle(.iconOnly)
                }
                .liquidGlassInteractive()
                .keyboardShortcut("]", modifiers: [.command])
                .disabled(forwardStack.isEmpty)
                .accessibilityIdentifier("forward-button")
            }
        }
    }

    @ViewBuilder
    private var urlField: some View {
        TextField("Enter a URL", text: $url)
            .focused(isURLFocused)
            .padding(10)
            .liquidGlassBar()
            .accessibilityIdentifier("url-field")
    }

    @ViewBuilder
    private var actionButtons: some View {
        LiquidGlassToolbar {
            HStack(spacing: 8) {
                Button(action: { showAddBookmark = true }) {
                    Label("Add Bookmark", systemImage: "bookmark.fill")
                        .labelStyle(.iconOnly)
                }
                .liquidGlassInteractive()
                .disabled(currentHost.isEmpty)
                .accessibilityIdentifier("add-bookmark-button")

                Button(action: { showBookmarks = true }) {
                    Label("Bookmarks", systemImage: "book")
                        .labelStyle(.iconOnly)
                }
                .liquidGlassInteractive()
                .accessibilityIdentifier("bookmarks-history-button")

                shareLink
            }
        }
    }

    @ViewBuilder
    private var shareLink: some View {
        let shareURL = GopherLocation(url).shareURL(throughProxy: shareThroughProxy)

        ShareLink(item: shareURL) {
            Label("Share", systemImage: "square.and.arrow.up")
                .labelStyle(.iconOnly)
        }
        .liquidGlassInteractive()
    }

    @ViewBuilder
    private var goButton: some View {
        Button("Go", action: onGo)
            .buttonStyle(.liquidGlass)
            .keyboardShortcut(.defaultAction)
            .accessibilityIdentifier("go-button")
    }
}
#endif

struct HomeButtonTooltipWrapper<Content: View>: View {
    @Binding var isVisible: Bool
    let message: String
    let onAutoDismiss: () -> Void
    @ViewBuilder let content: () -> Content

    var body: some View {
        ZStack(alignment: .top) {
            content()
            HomeTooltip(isVisible: $isVisible, message: message, onAutoDismiss: onAutoDismiss)
        }
    }
}

struct HomeTooltip: View {
    @Binding var isVisible: Bool
    let message: String
    let onAutoDismiss: () -> Void
    @State private var didScheduleDismiss = false

    var body: some View {
        if isVisible {
            HomeTooltipCard(message: message)
                .offset(y: -72)
                .transition(.move(edge: .top).combined(with: .opacity))
                .onAppear {
                    scheduleAutoDismiss()
                }
        }
    }

    private func scheduleAutoDismiss() {
        guard !didScheduleDismiss else { return }
        didScheduleDismiss = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 6) {
            if isVisible {
                withAnimation(.spring()) {
                    isVisible = false
                }
                onAutoDismiss()
            }
        }
    }
}

private struct HomeTooltipCard: View {
    let message: String

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Tip")
                .font(.caption.bold())
                .foregroundStyle(.secondary)

            Text(message)
                .font(.caption)
                .multilineTextAlignment(.leading)
        }
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: 12)
                .fill(tooltipBackground)
                .shadow(color: .black.opacity(0.1), radius: 6, x: 0, y: 4)
        )
        .frame(maxWidth: 220)
    }

    private var tooltipBackground: Color {
        #if os(macOS)
            Color(nsColor: NSColor.windowBackgroundColor)
        #else
            Color(uiColor: .systemBackground)
        #endif
    }
}

// MARK: - Find in Page Bar

struct FindInPageBar: View {
    @Binding var findText: String
    @Binding var currentIndex: Int
    let totalMatches: Int
    var isFocused: FocusState<Bool>.Binding
    let onDismiss: () -> Void

    var body: some View {
        HStack(spacing: 8) {
            HStack(spacing: 4) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(.secondary)

                TextField("Find in page", text: $findText)
                    .textFieldStyle(.plain)
                    .focused(isFocused)
                    .accessibilityIdentifier("find-in-page-field")
                    #if os(iOS)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    #endif

                if !findText.isEmpty {
                    Text("\(totalMatches > 0 ? currentIndex + 1 : 0)/\(totalMatches)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .background(Color.gray.opacity(0.2))
            .clipShape(.rect(cornerRadius: 8))

            if !findText.isEmpty {
                Button {
                    if totalMatches > 0 {
                        currentIndex = (currentIndex - 1 + totalMatches) % totalMatches
                    }
                } label: {
                    Image(systemName: "chevron.up")
                }
                .disabled(totalMatches == 0)
                .accessibilityIdentifier("find-previous-button")

                Button {
                    if totalMatches > 0 {
                        currentIndex = (currentIndex + 1) % totalMatches
                    }
                } label: {
                    Image(systemName: "chevron.down")
                }
                .disabled(totalMatches == 0)
                .accessibilityIdentifier("find-next-button")
            }

            Button("Done", action: onDismiss)
                .fontWeight(.medium)
                .accessibilityIdentifier("find-done-button")
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(.regularMaterial)
        .onAppear {
            isFocused.wrappedValue = true
        }
    }
}
