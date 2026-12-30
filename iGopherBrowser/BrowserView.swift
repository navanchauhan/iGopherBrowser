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
    #if !os(Linux)
    @Environment(\.colorScheme) private var colorScheme
    #endif

    @AppStorage("homeURL") var homeURL: URL = URL(string: "gopher://gopher.navan.dev:70/")!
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
        #if os(Linux)
        crtMode ? crtPhosphorColor : linkColour
        #else
        crtMode ? crtPhosphorColor : linkColour.readable(in: colorScheme)
        #endif
    }

    private var effectiveTextColor: Color {
        crtMode ? crtPhosphorColor : .primary
    }

    @State var homeURLString = "gopher://gopher.navan.dev:70/"

    @State private var session = BrowserSession()

    @Binding public var hosts: [GopherNode]
    @Binding var selectedNode: GopherNode?
    /// The tabs this page belongs to, if any.
    private let tabs: BrowserTabs?
    private let tabID: UUID?
    private let canSplit: Bool
    #if !os(Linux)
    @State private var following = FollowingStore.shared
    @State private var pageStore = PageStore.shared
    @State private var isExporting = false
    @State private var offersNotifications = false
    @State private var problem: String?
    @AppStorage("hasOfferedPostNotifications") private var hasOfferedNotifications = false
    #endif
    #if os(macOS)
    @State private var keyMonitor: Any?
    #endif

    /// Side by side, only one page responds to the toolbar and the keyboard.
    private var isActive: Bool { tabs == nil || tabs?.activeID == tabID }

    @MainActor
    init(hosts: Binding<[GopherNode]>, selectedNode: Binding<GopherNode?>) {
        self.init(hosts: hosts, selectedNode: selectedNode, session: BrowserSession())
    }

    @MainActor
    init(
        hosts: Binding<[GopherNode]>,
        selectedNode: Binding<GopherNode?>,
        session: BrowserSession,
        tabs: BrowserTabs? = nil,
        tabID: UUID? = nil,
        canSplit: Bool = false
    ) {
        self.tabs = tabs
        self.tabID = tabID
        self.canSplit = canSplit
        self._hosts = hosts
        self._selectedNode = selectedNode
        self._session = State(initialValue: session)
    }

    @State private var searchText: String = ""
    @State private var showSearchInput = false
    @State var selectedSearchItem: Int?

    #if os(Linux)
    @State private var sidebarFile: GopherNode?
    #endif
    @State private var sessionNode: GopherNode?
    @State private var showPreferences = false
    @State private var showBookmarks = false
    @State private var showAddBookmark = false


    @State private var showHomeTooltip: Bool = false
    @State private var didApplyScreenshotLaunchState = false
    @State private var didLoadInitialHome = false

    @FocusState private var isURLFocused: Bool
    @State private var listWidth: CGFloat = 0
    @State private var topInset: CGFloat = 0
    @State private var listTop: CGFloat = 0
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

    #if os(iOS) || os(Linux)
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
        pageWithLibrary
        .onAppear {
            session.hosts = hosts
            applyScreenshotLaunchStateIfNeeded()
            if !LaunchConfiguration.isUITesting && !didLoadInitialHome {
                didLoadInitialHome = true
                if session.address == nil && !session.isLoading {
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
            guard keyMonitor == nil else { return }
            keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
                guard isActive else { return event }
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
        #if os(macOS)
        .onDisappear {
            if let keyMonitor { NSEvent.removeMonitor(keyMonitor) }
            keyMonitor = nil
        }
        #endif
        .background {
            // Hidden button for Command+F keyboard shortcut on iOS
            if isActive { Button("") {
                if !session.items.isEmpty {
                    showFindInPage = true
                }
            }
            .keyboardShortcut("f", modifiers: .command)
            .hidden() }
        }
    }

    // The compiler can't check all of this as one expression, so it is in layers.
    private var requestedPage: some View {
        pageStack {
            page
        }
        #if !os(Linux)
        .modifier(PageSheets(
            session: session, isExporting: $isExporting, offersNotifications: $offersNotifications,
            problem: $problem))
        .onChange(of: session.request?.id, initial: true) {
            guard let request = session.takeRequest() else { return }
            // A link or notification can arrive while a sheet covers the page.
            showBookmarks = false
            showPreferences = false
            showAddBookmark = false
            tabs?.isListShown = false
            open(request.location, from: request.source)
        }
        .onChange(of: session.files) { _, files in
            if let file = files.last { following.markRead(file.location) }
        }
        // Touching either page makes it the active one.
        #if os(visionOS)
        .simultaneousGesture(TapGesture().onEnded { activate() }, isEnabled: isSplit)
        #else
        .gesture(TouchRecognizer(isEnabled: isSplit, action: activate))
        #endif
        #endif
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
    }

    private var pageWithSearch: some View {
        requestedPage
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
                            "applicationSearchError", parameters: ["gopherURL": reportedAddress]
                        )
                    }
                }
            }
        }
        .sheet(item: $sessionNode) { node in
            if let item = node.item { SessionInfoView(item: item) }
        }
        #if os(Linux)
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
                .frame(minWidth: 480, minHeight: 360)
            }
        }
        #endif
        .onChange(of: session.searchContext) { _, newValue in
            if newValue != nil {
                searchText = ""
                selectedSearchItem = nil
                showSearchInput = true
            }
        }
        #if os(Linux)
        .onOpenURL { gopherURL in
            self.session.urlText = gopherURL.absoluteString
            performGopherRequest()
        }
        #endif
    }

    private var pageWithLibrary: some View {
        pageWithSearch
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
        .sheet(isPresented: $showBookmarks) { library }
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
    }

    private var library: some View {
        #if os(Linux)
        BookmarksHistoryView { host, port, selector in
            performGopherRequest(host: host, port: port, selector: selector)
        }
        #else
        BookmarksHistoryView(
            onSelectItem: { performGopherRequest(host: $0, port: $1, selector: $2) },
            onOpen: { open($0, from: $1) })
        #if os(iOS)
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.automatic)
        #endif
        #endif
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
            "applicationClickedHome", parameters: ["gopherURL": reportedAddress])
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
            open(item.location)
        case .search:
            session.searchContext = SearchContext(host: item.host, port: item.port, selector: item.selector)
        case .nameserver, .telnet, .tn3270Session:
            sessionNode = GopherNode(host: item.host, port: item.port, selector: item.selector, item: item)
        default:
            #if os(Linux)
            sidebarFile = GopherNode(host: item.host, port: item.port, selector: item.selector, item: item)
            #else
            session.files = [OpenFile(location: item.location, title: item.message)]
            #endif
        }
    }

    @ViewBuilder
    private var page: some View {
        VStack(spacing: 0) {
            #if !os(Linux)
            if let tabs, canSplit, tabs.tabs.count > 1, !isSplit {
                TabStrip(tabs: tabs)
            }
            if isSplit {
                // Marks the page that the toolbar and the library act on.
                Rectangle()
                    .fill(isActive ? AnyShapeStyle(.tint) : AnyShapeStyle(.clear))
                    .frame(height: 2)
            }
            #endif
            if let date = session.savedCopyDate {
                SavedCopyBar(date: date) { performGopherRequest(clearForward: false) }
            }
            #if os(Linux)
            pageContent
            #else
            ZStack {
                let file = isSplit ? session.files.last : nil
                pageContent
                    .opacity(file == nil ? 1 : 0)
                    .allowsHitTesting(file == nil)
                    .accessibilityHidden(file != nil)
                if let file { FileView(file).id(file) }
            }
            #endif
            addressBar
        }
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        // On iPhone the browser is the root screen, so there is nothing to go back to.
        .navigationBarBackButtonHidden(horizontalSizeClass == .compact)
        .toolbar { if showsToolbar { browserToolbar } }
        #endif
    }

    @ViewBuilder
    private var pageContent: some View {
        VStack(spacing: 0) {
            if session.isLoading && session.items.isEmpty {
                BrowserLoadingState()
            } else if let errorMessage = session.errorMessage, session.items.isEmpty {
                BrowserErrorState(message: errorMessage) {
                    performGopherRequest(clearForward: false)
                }
            } else if session.items.count >= 1 {
                pageRows
            } else {
                ContentUnavailableView {
                    Label("Your Gopher Home", systemImage: "house")
                } description: {
                    Text("Open your homepage or enter a Gopher address below.")
                } actions: {
                    Button("Open Home", action: handleHomeTap)
                        .buttonStyle(.borderedProminent)
                        .foregroundStyle(crtMode ? .black : .white)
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
    }

    @ViewBuilder
    private var addressBar: some View {
        #if os(iOS)
            BrowserAddressBar(
                url: $session.urlText,
                showHomeTooltip: $showHomeTooltip,
                homeTooltipMessage: homeTooltipMessage,
                onHomeTooltipAutoDismiss: { dismissHomeTooltip() },
                onGo: {
                    TelemetryDeck.signal(
                        "applicationClickedGo", parameters: ["gopherURL": reportedAddress])
                    hideKeyboard()
                    performGopherRequest()
                }
            )
        #elseif os(Linux)
            // OmniKit's own toolbar, which has no tabs or page menu.
            macOSToolbarView(
                url: $session.urlText,
                isURLFocused: $isURLFocused,
                homeURL: homeURL,
                shareThroughProxy: shareThroughProxy,
                shareURL: shareURL,
                backwardStack: session.backwardStack,
                canGoBack: session.canGoBack,
                forwardStack: session.forwardStack,
                currentHost: currentHost,
                showAddBookmark: $showAddBookmark,
                showBookmarks: $showBookmarks,
                showPreferences: $showPreferences,
                onGo: {
                    TelemetryDeck.signal(
                        "applicationClickedGo", parameters: ["gopherURL": reportedAddress])
                    performGopherRequest()
                },
                onHome: { handleHomeTap() },
                onBack: { goBack() },
                onForward: { goForward() },
                showHomeTooltip: $showHomeTooltip,
                homeTooltipMessage: homeTooltipMessage,
                onHomeTooltipAutoDismiss: { dismissHomeTooltip() }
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
                onShowTabs: { tabs?.isListShown = true },
                tabCount: tabs?.tabs.count ?? 1,
                isActive: isActive,
                pageMenu: AnyView(pageMenu),
                onGo: {
                    TelemetryDeck.signal(
                        "applicationClickedGo", parameters: ["gopherURL": reportedAddress])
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
    private var browserToolbar: some ToolbarContent {
        BrowserToolbar(
            tabCount: tabs?.tabs.count ?? 1,
            canGoBack: session.canGoBack,
            canGoForward: !session.forwardStack.isEmpty,
            onBack: { goBack() },
            onForward: { goForward() },
            onHome: { handleHomeTap() },
            onShowBookmarks: { showBookmarks = true },
            onShowTabs: { tabs?.isListShown = true }
        ) {
            pageMenu
            ShareLink(item: shareURL) {
                Label("Share", systemImage: "square.and.arrow.up")
            }
            Divider()
            Button("Settings", systemImage: "gear") { showPreferences = true }
                .accessibilityIdentifier("settings-button")
        }
    }
    #endif

    private var pageRows: some View {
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
                        openSession: { open($0) },
                        openFile: { item in
                            #if !os(Linux)
                            activate()
                            #endif
                            open(item)
                        }
                    )
                    .id(idx)
                    .listRowBackground(rowBackgroundColor(for: idx))
                    #if os(Linux)
                    .onAppear { session.rowAppeared(idx) }
                    #else
                    // Rows also appear under the bars, so go by where they are. Measuring the row
                    // itself would make the list forget its insets and separators.
                    .background {
                        Color.clear.onGeometryChange(for: Bool.self) {
                            $0.frame(in: .global).midY > listTop
                        } action: { isBelowTop in
                            if isBelowTop { session.rowAppeared(idx) } else { session.rowDisappeared(idx) }
                        }
                    }
                    #endif
                    .onDisappear { session.rowDisappeared(idx) }
                    #if !os(Linux)
                    .contextMenu { linkMenu(for: item) }
                    #endif
                }
            }
            .listStyle(.plain)
            #if !os(Linux)
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { listWidth = $0 }
            .onGeometryChange(for: CGFloat.self) { $0.frame(in: .global).minY } action: { listTop = $0 }
            // iPhone Duo has no status bar above the page, so keep the first
            // line away from the rounded corners.
            .onGeometryChange(for: CGFloat.self) { $0.safeAreaInsets.top } action: { topInset = $0 }
            .contentMargins(.top, max(0, 16 - topInset), for: .scrollContent)
            #endif
            .environment(\.defaultMinListRowHeight, 0)
            .scrollContentBackground(crtMode ? .hidden : .automatic)
            .background(crtMode ? Color.clear : Color.clear)
            .clipShape(.rect(cornerRadius: 10))
            .background { FirstAppearance { session.restoreScrollPosition() } }
            .onChange(of: session.scrollTarget) { _, target in
                // Asking for the first row at the bottom goes to the very top, with its margin.
                if let target { proxy.scrollTo(target.row, anchor: target.row == 0 ? .bottom : .top) }
            }
            #if !os(Linux)
            .refreshable {
                if let location = session.currentLocation {
                    await session.load(location, clearForward: false)
                }
            }
            #endif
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
    }

    @ViewBuilder
    private func pageStack<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        #if os(Linux)
        NavigationStack { content() }
        #else
        if isSplit {
            // A stack here would show files on top of both pages.
            content()
        } else {
            NavigationStack(path: Bindable(session).files) {
                content()
                    .navigationDestination(for: OpenFile.self) { FileView($0) }
            }
        }
        #endif
    }

    #if !os(Linux)
    /// Whether another page is on screen next to this one.
    private var isSplit: Bool { canSplit && tabs?.isSplit == true }

    private func activate() {
        if let tabID { tabs?.select(tabID) }
    }

    #if os(iOS)
    // The bar belongs to the whole window, where two sets of the same buttons would confuse.
    private var showsToolbar: Bool { isActive }
    #endif

    /// What someone can do with the page on screen.
    @ViewBuilder
    private var pageMenu: some View {
        if let tabs {
            Button("New Tab", systemImage: "plus.square.on.square") { tabs.newTab() }
                .accessibilityIdentifier("menu-new-tab-button")
            if tabs.isSplit {
                Button("Close Side by Side", systemImage: "rectangle") { tabs.closeSplit() }
                    .accessibilityIdentifier("close-split-button")
            } else if canSplit {
                Button("Side by Side", systemImage: "rectangle.split.2x1") { tabs.openBeside() }
                    .accessibilityIdentifier("open-split-button")
            }
            Divider()
        }
        #if os(iOS)
        // The bar has no room for this on iPhone.
        Button("Add Bookmark", systemImage: "bookmark") { showAddBookmark = true }
            .disabled(currentHost.isEmpty)
            .accessibilityIdentifier("add-bookmark-button")
        #endif
        Button("Find in Page", systemImage: "doc.text.magnifyingglass") { showFindInPage = true }
            .disabled(session.items.isEmpty)
            .accessibilityIdentifier("find-in-page-button")
        if let location = session.currentLocation, !session.items.isEmpty {
            if following.isFollowing(location) {
                Button("Stop Following", systemImage: "minus.circle") { following.unfollow(location) }
                    .accessibilityIdentifier("unfollow-button")
            } else {
                Button("Follow This Page", systemImage: "dot.radiowaves.up.forward") { follow(location) }
                    .accessibilityIdentifier("follow-button")
            }
            if pageStore.isKept(location) {
                Button("Remove Offline Copy", systemImage: "trash") { pageStore.removeKept(location) }
                    .accessibilityIdentifier("remove-offline-button")
            } else {
                Button("Keep Offline", systemImage: "arrow.down.circle") {
                    do {
                        try pageStore.keep(PageStore.menuData(session.items), for: location, title: location.title)
                    } catch {
                        problem = error.localizedDescription
                    }
                }
                .accessibilityIdentifier("keep-offline-button")
            }
            Button("Export as Text\u{2026}", systemImage: "square.and.arrow.down") { isExporting = true }
                .accessibilityIdentifier("export-text-button")
        }
    }

    private func follow(_ location: GopherLocation) {
        following.follow(location, title: location.title, content: PageContent(items: session.items))
        PostNotifications.shared.scheduleCheck()
        if !hasOfferedNotifications, !PostNotifications.shared.isEnabled, !LaunchConfiguration.isUITesting {
            hasOfferedNotifications = true
            offersNotifications = true
        }
    }

    @ViewBuilder
    private func linkMenu(for item: GopherItem) -> some View {
        let isPage = ![.info, .error, .search, .telnet, .tn3270Session, .nameserver].contains(item.parsedItemType)
            && !item.selector.hasPrefix("URL:")
        if isPage {
            if let tabs {
                Button("Open in New Tab", systemImage: "plus.square.on.square") { tabs.newTab(item.location) }
                if canSplit {
                    Button("Open Side by Side", systemImage: "rectangle.split.2x1") {
                        activate()
                        tabs.openBeside(item.location)
                    }
                }
            }
            ShareLink("Share Link", item: item.location.shareURL(throughProxy: shareThroughProxy))
        }
    }
    #endif

    private func openLink(_ url: URL) {
        if url.scheme?.lowercased() == "gopher" {
            open(GopherLocation(url.absoluteString))
        } else {
            openURL(url: url)
        }
    }

    /// What telemetry may see of the address field, which can also hold search words.
    private var reportedAddress: String {
        GopherLocation.typed(session.urlText).withoutSearchWords.displayString
    }

    private func performGopherRequest(
        host: String = "", port: Int = -1, selector: String = "", type: Character = "1",
        clearForward: Bool = true
    ) {
        if host.isEmpty {
            // Reload the exact page unless the address was edited.
            let current = session.currentLocation
            let isUnchanged = session.urlText == current?.displayString
            open(isUnchanged ? current! : .typed(session.urlText), clearForward: clearForward)
        } else {
            open(GopherLocation(host: host, port: port == -1 ? 70 : port, selector: selector, type: type),
                 clearForward: clearForward)
        }
    }

    private func open(
        _ location: GopherLocation, clearForward: Bool = true, from source: PageSource = .network
    ) {
        #if !os(Linux)
        activate()
        #endif
        guard location.type == "1" || location.type == "7" else {
            let item = location.item()
            open(item)
            #if !os(Linux)
            if !session.files.isEmpty { session.files[0].source = source }
            #endif
            return
        }
        session.files = []
        // Another tab may have added pages since this one last loaded.
        session.hosts = hosts

        Task {
            let succeeded = await session.load(location, clearForward: clearForward, from: source)
            syncSessionOutputs()
            if let errorMessage = session.errorMessage {
                TelemetryDeck.signal(
                    "applicationRequestError",
                    parameters: ["gopherURL": reportedAddress, "errorMessage": errorMessage])
            } else if succeeded {
                saveCurrentLocationToHistory()
                #if !os(Linux)
                following.markRead(location)
                #endif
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
            title: location.title,
            host: location.host,
            port: location.port,
            selector: location.selector
        )
        modelContext.insert(historyItem)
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

/// Says that the page on screen is an older copy.
private struct SavedCopyBar: View {
    let date: Date
    let reload: () -> Void

    var body: some View {
        HStack {
            Text("Saved copy from \(date.formatted(date: .abbreviated, time: .shortened))")
                .font(.caption)
                .foregroundStyle(.secondary)
                .accessibilityIdentifier("saved-copy-label")
            Spacer()
            Button("Reload", action: reload)
                .font(.caption)
                .accessibilityIdentifier("reload-button")
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 6)
    }
}

/// Runs once for each new view, but not when the same view returns to the screen.
private struct FirstAppearance: View {
    let action: () -> Void
    @State private var hasAppeared = false

    var body: some View {
        Color.clear.onAppear {
            guard !hasAppeared else { return }
            hasAppeared = true
            action()
        }
    }
}

#if !os(Linux)
/// Notices taps without taking them from the buttons and links below, unlike `TapGesture`.
#if os(macOS)
private struct TouchRecognizer: NSGestureRecognizerRepresentable {
    let isEnabled: Bool
    let action: () -> Void

    func makeNSGestureRecognizer(context: Context) -> NSClickGestureRecognizer {
        let recognizer = NSClickGestureRecognizer()
        recognizer.delaysPrimaryMouseButtonEvents = false
        recognizer.delegate = context.coordinator
        return recognizer
    }

    func updateNSGestureRecognizer(_ recognizer: NSClickGestureRecognizer, context: Context) {
        recognizer.isEnabled = isEnabled
    }

    func handleNSGestureRecognizerAction(_ recognizer: NSClickGestureRecognizer, context: Context) { action() }

    func makeCoordinator(converter: CoordinateSpaceConverter) -> Coordinator { Coordinator() }

    final class Coordinator: NSObject, NSGestureRecognizerDelegate {
        func gestureRecognizer(
            _ recognizer: NSGestureRecognizer, shouldRecognizeSimultaneouslyWith other: NSGestureRecognizer
        ) -> Bool { true }
    }
}
#elseif os(iOS)
private struct TouchRecognizer: UIGestureRecognizerRepresentable {
    let isEnabled: Bool
    let action: () -> Void

    func makeUIGestureRecognizer(context: Context) -> UITapGestureRecognizer {
        let recognizer = UITapGestureRecognizer()
        recognizer.cancelsTouchesInView = false
        recognizer.delegate = context.coordinator
        return recognizer
    }

    func updateUIGestureRecognizer(_ recognizer: UITapGestureRecognizer, context: Context) {
        recognizer.isEnabled = isEnabled
    }

    func handleUIGestureRecognizerAction(_ recognizer: UITapGestureRecognizer, context: Context) { action() }

    func makeCoordinator(converter: CoordinateSpaceConverter) -> Coordinator { Coordinator() }

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        func gestureRecognizer(
            _ recognizer: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer
        ) -> Bool { true }
    }
}
#endif

/// Kept apart from the browser view, which is already as large as the compiler can check.
private struct PageSheets: ViewModifier {
    let session: BrowserSession
    @Binding var isExporting: Bool
    @Binding var offersNotifications: Bool
    @Binding var problem: String?

    private var location: GopherLocation { session.currentLocation ?? GopherLocation("") }

    func body(content: Content) -> some View {
        content
            .fileExporter(
                isPresented: $isExporting,
                document: isExporting ? TextFile(text: PageExport.text(session.items, from: location)) : nil,
                contentType: .plainText,
                defaultFilename: PageExport.fileName(location.title)
            ) { result in
                if case .failure(let error) = result { problem = error.localizedDescription }
            }
            .alert("Notify You About New Posts?", isPresented: $offersNotifications) {
                Button("Notify Me") { Task { _ = await PostNotifications.shared.setEnabled(true) } }
                Button("Not Now", role: .cancel) {}
            } message: {
                Text("iGopherBrowser can check the pages you follow in the background. You can change this in Settings.")
            }
            .alert("Could Not Save", isPresented: Binding(get: { problem != nil }, set: { if !$0 { problem = nil } })) {
                Button("OK") {}
            } message: {
                Text(problem ?? "")
            }
    }
}
#endif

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
        // Without this, the identifier replaces the one of the button.
        .accessibilityElement(children: .contain)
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
    let onShowTabs: () -> Void
    let tabCount: Int
    /// Side by side, the keyboard works on one page only.
    let isActive: Bool
    let pageMenu: AnyView
    let onGo: () -> Void
    let onHome: () -> Void
    let onBack: () -> Void
    let onForward: () -> Void
    @Binding var showHomeTooltip: Bool
    let homeTooltipMessage: String
    let onHomeTooltipAutoDismiss: () -> Void

    var body: some View {
        ViewThatFits(in: .horizontal) {
            bar(isCompact: false)
            bar(isCompact: true)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
    }

    private func bar(isCompact: Bool) -> some View {
        HStack(spacing: 8) {
            navigationButtons
            urlField.frame(minWidth: isCompact ? 80 : 220)
            actionButtons(isCompact: isCompact)
            goButton.fixedSize()
        }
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
                    .keyboardShortcut(isActive ? KeyboardShortcut("r") : nil)
                    .accessibilityIdentifier("home-button")
                }

                Button(action: onBack) {
                    Label("Back", systemImage: "chevron.left")
                        .labelStyle(.iconOnly)
                }
                .liquidGlassInteractive()
                .keyboardShortcut(isActive ? KeyboardShortcut("[") : nil)
                .disabled(!canGoBack)
                .accessibilityIdentifier("back-button")

                Button(action: onForward) {
                    Label("Forward", systemImage: "chevron.right")
                        .labelStyle(.iconOnly)
                }
                .liquidGlassInteractive()
                .keyboardShortcut(isActive ? KeyboardShortcut("]") : nil)
                .disabled(forwardStack.isEmpty)
                .accessibilityIdentifier("forward-button")
            }
        }
    }

    @ViewBuilder
    private var urlField: some View {
        TextField("Search or enter an address", text: $url)
            .focused(isURLFocused)
            .padding(10)
            .liquidGlassBar()
            .accessibilityIdentifier("url-field")
    }

    @ViewBuilder
    private func actionButtons(isCompact: Bool) -> some View {
        LiquidGlassToolbar {
            HStack(spacing: 8) {
                if !isCompact { libraryButtons }

                Menu {
                    pageMenu
                    if isCompact {
                        Divider()
                        Button("Add Bookmark", systemImage: "bookmark") { showAddBookmark = true }
                            .disabled(currentHost.isEmpty)
                        Button("Bookmarks", systemImage: "book") { showBookmarks = true }
                        Button("Tabs (\(tabCount))", systemImage: "square.on.square", action: onShowTabs)
                        ShareLink(item: shareURL)
                    }
                } label: {
                    Label("More", systemImage: "ellipsis")
                        .labelStyle(.iconOnly)
                }
                .menuIndicator(.hidden)
                .fixedSize()
                .liquidGlassInteractive()
                .accessibilityIdentifier("browser-menu-button")
            }
        }
    }

    @ViewBuilder
    private var libraryButtons: some View {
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

        Button(action: onShowTabs) {
            Label("Tabs (\(tabCount))", systemImage: "square.on.square")
                .labelStyle(.iconOnly)
        }
        .liquidGlassInteractive()
        .accessibilityIdentifier("tabs-button")

        shareLink
    }

    private var shareURL: URL { GopherLocation(url).shareURL(throughProxy: shareThroughProxy) }

    private var shareLink: some View {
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
            .keyboardShortcut(isActive ? .defaultAction : nil)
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
