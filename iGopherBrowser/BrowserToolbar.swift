//
//  BrowserToolbar.swift
//  iGopherBrowser
//

#if os(iOS)
import SwiftUI

/// Browser actions as standard toolbar items. The system decides where they go: along the
/// bottom on most iPhones, and down the side on iPhone Duo, where it also moves the
/// lowest-priority items into its overflow menu when space runs out.
///
/// Every item needs a title and a symbol. Text-only and custom views can't move to the side.
struct BrowserToolbar<PageMenu: View>: ToolbarContent {
    let tabCount: Int
    let canGoBack: Bool
    let canGoForward: Bool
    let onBack: () -> Void
    let onForward: () -> Void
    let onHome: () -> Void
    let onShowBookmarks: () -> Void
    let onShowTabs: () -> Void
    @ViewBuilder let pageMenu: PageMenu

    var body: some ToolbarContent {
        if #available(iOS 27.0, *) {
            navigationItems.visibilityPriority(.high)
        } else {
            navigationItems
        }
        ToolbarSpacer(.flexible, placement: .bottomBar)
        ToolbarItem(placement: .bottomBar) {
            Button("Home", systemImage: "house", action: onHome)
                .accessibilityIdentifier("home-button")
        }
        ToolbarSpacer(.flexible, placement: .bottomBar)
        ToolbarItemGroup(placement: .bottomBar) {
            Button("Tabs", systemImage: "square.on.square", action: onShowTabs)
                .accessibilityValue("\(tabCount) open")
                .accessibilityIdentifier("tabs-button")
            Button("Bookmarks and History", systemImage: "book", action: onShowBookmarks)
                .accessibilityIdentifier("bookmarks-history-button")
            Menu("More", systemImage: "ellipsis") {
                pageMenu
            }
            .accessibilityIdentifier("browser-menu-button")
        }
    }

    private var navigationItems: some ToolbarContent {
        ToolbarItemGroup(placement: .bottomBar) {
            Button("Back", systemImage: "chevron.left", action: onBack)
                .disabled(!canGoBack)
                .accessibilityIdentifier("back-button")
            Button("Forward", systemImage: "chevron.right", action: onForward)
                .disabled(!canGoForward)
                .accessibilityIdentifier("forward-button")
        }
    }
}

/// The address field stays with the page, because the system keeps text fields out of
/// side toolbars.
struct BrowserAddressBar: View {
    @Binding var url: String
    @Binding var showHomeTooltip: Bool
    let homeTooltipMessage: String
    let onHomeTooltipAutoDismiss: () -> Void
    let onGo: () -> Void
    @Environment(\.pageMargin) private var margin
    @AppStorage("crtMode") private var crtMode = false

    var body: some View {
        HStack(spacing: 8) {
            TextField("Search or enter an address", text: $url)
                // Unlike the URL keyboard, this one has a space bar for searches.
                .keyboardType(.webSearch)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .submitLabel(.go)
                .onSubmit(onGo)
                .accessibilityLabel("Gopher address")
                .accessibilityIdentifier("url-field")
                .padding(.horizontal, 12)
                .frame(minHeight: 44)
                .background(Color(uiColor: .secondarySystemBackground), in: .rect(cornerRadius: 12))

            Button(action: onGo) {
                Label("Go", systemImage: "arrow.up")
                    .labelStyle(.iconOnly)
                    .font(.body.weight(.semibold))
                    .frame(width: 44, height: 44)
                    .background(.tint, in: .rect(cornerRadius: 12))
                    // The phosphor colours are too bright for a white arrow.
                    .foregroundStyle(crtMode ? .black : .white)
            }
            .keyboardShortcut(.defaultAction)
            .buttonStyle(.plain)
            .accessibilityIdentifier("go-button")
        }
        .padding(.horizontal, margin)
        .padding(.vertical, 8)
        .frame(maxWidth: 720)
        .frame(maxWidth: .infinity)
        .overlay(alignment: .top) {
            HomeTooltip(
                isVisible: $showHomeTooltip,
                message: homeTooltipMessage,
                onAutoDismiss: onHomeTooltipAutoDismiss
            )
        }
    }
}
#endif
