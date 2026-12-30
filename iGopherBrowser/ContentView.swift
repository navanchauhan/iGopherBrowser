//
//  ContentView.swift
//  iGopherBrowser
//
//  Created by Navan Chauhan on 12/12/23.
//

import GopherHelpers
import SwiftGopherClient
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
    @State var browserSession = BrowserSession()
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
    private static let whatsNewFeatures = [
        WhatsNewFeature(
            id: "crt-mode",
            title: "CRT Display Mode",
            message:
                "Immerse yourself in phosphor glow, scanlines, and subtle vignette effects for every Gopherhole. You can change the display style anytime in Settings.",
            iconSystemName: "display"
        )
    ]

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
                        BrowserLibrarySidebar { node in
                            selectedNode = node
                            compactColumn = .detail
                        }
                    } detail: {
                        BrowserView(hosts: $hosts, selectedNode: $selectedNode, session: browserSession)
                    }
                    .navigationSplitViewStyle(.balanced)
                    .onGeometryChange(for: Bool.self) { $0.size.width < 700 } action: { isNarrow = $0 }
                    .onChange(of: isNarrow) { updateSidebar() }
                    // The system shows the sidebar again when the display unfolds.
                    .onChange(of: horizontalSizeClass) { updateSidebar() }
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
                        BrowserView(hosts: $hosts, selectedNode: $selectedNode)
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
                onPrimaryAction: {
                    activateCRTPreview()
                },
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
        .onAppear {
            evaluateWhatsNewPresentation()
        }
        .onChange(of: hasFinishedFirstRunTips) { _, _ in
            evaluateWhatsNewPresentation()
        }
    }

    #if os(iOS)
    private func updateSidebar() {
        columnVisibility = isNarrow ? .detailOnly : .all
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

    private func activateCRTPreview() {
        crtMode = true
        crtPhosphorColor = CRTPhosphorColor.amber.rawValue
    }

}

//#Preview {
//  ContentView()
//  //.modelContainer(for: Item.self, inMemory: true)
//}
