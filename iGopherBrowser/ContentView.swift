//
//  ContentView.swift
//  iGopherBrowser
//
//  Created by Navan Chauhan on 12/12/23.
//

import GopherHelpers
import SwiftUI

struct GopherNode: Identifiable, Equatable {
    static func == (lhs: GopherNode, rhs: GopherNode) -> Bool {
        return lhs.host == rhs.host && lhs.port == rhs.port && lhs.selector == rhs.selector
    }

    var id: String {
        "\(host):\(port):\(selector == "/" ? "" : selector)"
    }

    var host: String
    let port: Int
    var selector: String
    var message: String?
    let item: GopherItem?
    var children: [GopherNode]?
}

struct ContentView: View {

    @State public var hosts: [GopherNode] = []
    @State private var selectedNode: GopherNode?
    #if os(Linux)
    @State private var browserSession = BrowserSession(cache: PageStore.shared)
    #else
    @State private var tabs: BrowserTabs
    @State private var notifications = PostNotifications.shared
    @Environment(\.scenePhase) private var scenePhase
    #endif
    #if os(iOS)
    @State private var compactColumn = NavigationSplitViewColumn.detail
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    // Below this width the sidebar would cover the page, for example on iPhone Duo opened
    // in portrait.
    @State private var isNarrow = true
    @State private var columnVisibility = NavigationSplitViewVisibility.detailOnly
    #else
    @State private var columnVisibility = NavigationSplitViewVisibility.all
    #endif

    @AppStorage("crtMode") var crtMode: Bool = false
    #if os(Linux)
    @AppStorage("crtScanlines") private var crtScanlines = true
    @AppStorage("crtVignette") private var crtVignette = true
    #endif
    @AppStorage("crtPhosphorColor") private var crtPhosphorColor: String = CRTPhosphorColor.green.rawValue
    @AppStorage("accentColour") private var accentColour: Color = .blue
    @AppStorage("hasFinishedFirstRunTips") private var hasFinishedFirstRunTips: Bool = false
    @AppStorage("lastSeenWhatsNewVersion") private var lastSeenWhatsNewVersion: String = ""

    @State private var showWhatsNew = false
    private static let crtFeature = WhatsNewFeature(
        id: "crt-mode",
        title: "CRT Display Mode",
        message: "Phosphor glow, scanlines and a subtle vignette for every Gopherhole. Change the style anytime in Settings.",
        iconSystemName: "display"
    )
    #if os(Linux)
    private static let whatsNewFeatures = [crtFeature]
    #else
    private static let whatsNewFeatures = [
        WhatsNewFeature(
            id: "tabs",
            title: "Tabs, Side by Side",
            message: "Open several pages at once. On a wide screen, two of them fit next to each other.",
            iconSystemName: "square.on.square"
        ),
        WhatsNewFeature(
            id: "following",
            title: "Follow Phlogs and Feeds",
            message: "Choose More > Follow This Page to see new posts in your library. You can also get notifications.",
            iconSystemName: "dot.radiowaves.up.forward"
        ),
        WhatsNewFeature(
            id: "offline",
            title: "Read Offline",
            message: "Keep any page or file on this device. Going back is instant, and pages you visited still open when a server is down.",
            iconSystemName: "arrow.down.circle"
        ),
        WhatsNewFeature(
            id: "search",
            title: "Search Gopherspace",
            message: "Type words instead of an address to search with Veronica-2.",
            iconSystemName: "magnifyingglass"
        ),
        crtFeature,
    ]
    #endif

    #if os(Linux)
    init() {}
    #else
    init(browserSession: BrowserSession? = nil) {
        _tabs = State(initialValue: browserSession.map { BrowserTabs(session: $0) } ?? BrowserTabs())
    }

    /// Two pages fit side by side unless this is an iPhone, or a folded iPhone Duo.
    private var canSplit: Bool {
        #if os(iOS)
        horizontalSizeClass == .regular
        #else
        true
        #endif
    }

    private var panes: some View {
        PagePanes(tabs: tabs, hosts: $hosts, selectedNode: $selectedNode, canSplit: canSplit)
    }
    #endif

    var body: some View {
        ZStack {
            #if !os(Linux)
            // Background for CRT mode
            if crtMode {
                CRTTheme.screenBackground
                    .ignoresSafeArea()
            }

            #endif
            // Main content
            Group {
                #if os(iOS)
                    // One split view for every size. Switching between two containers would
                    // discard the open page and any sheet each time iPhone Duo folds.
                    NavigationSplitView(
                        columnVisibility: $columnVisibility,
                        preferredCompactColumn: $compactColumn
                    ) {
                        BrowserLibrarySidebar(
                            onSelect: { node in
                                selectedNode = node
                                compactColumn = .detail
                            },
                            onOpen: { location, source in
                                tabs.open(location, from: source)
                                compactColumn = .detail
                            })
                    } detail: {
                        panes
                    }
                    .navigationSplitViewStyle(.balanced)
                    .onGeometryChange(for: Bool.self) { $0.size.width < 700 } action: { isNarrow = $0 }
                    .onChange(of: isNarrow) { updateSidebar() }
                    // The system shows the sidebar again when the display unfolds.
                    .onChange(of: horizontalSizeClass) { updateSidebar() }
                    // Two pages need the room more than the library does.
                    .onChange(of: tabs.isSplit) { updateSidebar() }
                #else
                    NavigationSplitView(columnVisibility: $columnVisibility) {
                        SidebarView(
                            hosts: hosts,
                            onSelect: { node in
                                selectedNode = node
                            }
                        )
                        .listStyle(.sidebar)
                    } detail: {
                        #if os(Linux)
                        BrowserView(hosts: $hosts, selectedNode: $selectedNode, session: browserSession)
                        #else
                        panes
                        #endif
                    }
                #endif
            }

            #if os(Linux)
            .adwaitaStyle("omni-reader")
            .crtEffect(CRTEffect(crtMode
                ? "terminal.\(crtPhosphorColor)\(crtScanlines ? ".scanline" : "")\(crtVignette ? ".vignette" : "")"
                : "identity"))
            #endif
        }
        .preferredColorScheme(crtMode ? .dark : nil)
        .sheet(isPresented: $showWhatsNew) {
            WhatsNewView(
                features: Self.whatsNewFeatures,
                dismissTitle: "Continue",
                onPrimaryAction: nil,
                onDismiss: {
                    lastSeenWhatsNewVersion = WhatsNewConfig.currentVersion
                    showWhatsNew = false
                }
            )
            #if os(macOS)
                .frame(width: 420, height: 520)
            #endif
        }
        // Covers the page, the sidebar and every sheet.
        .tint(crtMode ? (CRTPhosphorColor(rawValue: crtPhosphorColor) ?? .green).color : accentColour)
        #if !os(Linux)
        .onOpenURL { tabs.open(GopherLocation($0.absoluteString)) }
        .onChange(of: notifications.openedURL, initial: true) { openNotification() }
        .onChange(of: tabs.savedState) { tabs.save() }
        .onChange(of: scenePhase, initial: true) { _, phase in
            switch phase {
            case .active: Task { await FollowingStore.shared.check(olderThan: 15 * 60) }
            case .background: notifications.scheduleCheck()
            default: break
            }
        }
        .background {
            Button("") { tabs.newTab() }
                .keyboardShortcut("t", modifiers: .command)
                .hidden()
        }
        #endif
        .onAppear {
            evaluateWhatsNewPresentation()
        }
        .onChange(of: hasFinishedFirstRunTips) { _, _ in
            evaluateWhatsNewPresentation()
        }
    }

    #if os(iOS)
    private func updateSidebar() {
        columnVisibility = isNarrow || tabs.isSplit ? .detailOnly : .all
    }
    #endif

    #if !os(Linux)
    private func openNotification() {
        guard let url = notifications.openedURL else { return }
        notifications.openedURL = nil
        if url.hasPrefix("gopher:") {
            tabs.open(GopherLocation(url))
        } else if let url = URL(string: url) {
            FollowingStore.shared.markRead(url: url.absoluteString)
            openURL(url: url)
        }
    }
    #endif

    private func evaluateWhatsNewPresentation() {
        guard hasFinishedFirstRunTips else {
            showWhatsNew = false
            return
        }

        if lastSeenWhatsNewVersion != WhatsNewConfig.currentVersion {
            showWhatsNew = true
        }
    }

}

#if !os(Linux)
/// The page on screen, or two of them: side by side when wide, one above the other when tall.
private struct PagePanes: View {
    let tabs: BrowserTabs
    @Binding var hosts: [GopherNode]
    @Binding var selectedNode: GopherNode?
    let canSplit: Bool
    @State private var isWide = true

    var body: some View {
        let ids = canSplit ? tabs.panes : [tabs.activeID]
        let layout = isWide ? AnyLayout(HStackLayout(spacing: 1)) : AnyLayout(VStackLayout(spacing: 1))
        layout {
            ForEach(tabs.tabs.filter { ids.contains($0.id) }) { tab in
                BrowserView(
                    hosts: $hosts,
                    selectedNode: tab.id == tabs.activeID ? $selectedNode : .constant(nil),
                    session: tab.session, tabs: tabs, tabID: tab.id, canSplit: canSplit)
                    // Hides the colour of the line between the pages.
                    .background(.background)
                    #if os(iOS)
                    .environment(\.horizontalSizeClass, ids.count == 2 || !canSplit ? .compact : .regular)
                    #endif
            }
        }
        .sheet(isPresented: Bindable(tabs).isListShown) { TabsView(tabs: tabs) }
        .background(ids.count == 2 ? AnyShapeStyle(.separator) : AnyShapeStyle(.clear))
        .onGeometryChange(for: Bool.self) { $0.size.width >= $0.size.height } action: { isWide = $0 }
    }
}
#endif

//#Preview {
//  ContentView()
//  //.modelContainer(for: Item.self, inMemory: true)
//}
