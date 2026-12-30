#if os(Linux)
import Foundation
import OmniUICore

public struct macOSToolbarView<BackwardStack: Collection, ForwardStack: Collection>: View {
    @Binding private var url: String
    private var isURLFocused: FocusState<Bool>.Binding
    private let homeURL: URL
    private let shareThroughProxy: Bool
    private let pageURL: URL?
    private let canGoBack: Bool
    private let forwardStack: ForwardStack
    private let currentHost: String
    @Binding private var showAddBookmark: Bool
    @Binding private var showBookmarks: Bool
    @Binding private var showPreferences: Bool
    private let onGo: () -> Void
    private let onHome: () -> Void
    private let onBack: () -> Void
    private let onForward: () -> Void
    @Binding private var showHomeTooltip: Bool
    private let homeTooltipMessage: String
    private let onHomeTooltipAutoDismiss: () -> Void

    public init(
        url: Binding<String>,
        isURLFocused: FocusState<Bool>.Binding,
        homeURL: URL,
        shareThroughProxy: Bool,
        shareURL: URL? = nil,
        backwardStack: BackwardStack,
        canGoBack: Bool? = nil,
        forwardStack: ForwardStack,
        currentHost: String,
        showAddBookmark: Binding<Bool>,
        showBookmarks: Binding<Bool>,
        showPreferences: Binding<Bool>,
        onGo: @escaping () -> Void,
        onHome: @escaping () -> Void,
        onBack: @escaping () -> Void,
        onForward: @escaping () -> Void,
        showHomeTooltip: Binding<Bool>,
        homeTooltipMessage: String,
        onHomeTooltipAutoDismiss: @escaping () -> Void
    ) {
        self._url = url
        self.isURLFocused = isURLFocused
        self.homeURL = homeURL
        self.shareThroughProxy = shareThroughProxy
        self.pageURL = shareURL
        self.canGoBack = canGoBack ?? (backwardStack.count >= 2)
        self.forwardStack = forwardStack
        self.currentHost = currentHost
        self._showAddBookmark = showAddBookmark
        self._showBookmarks = showBookmarks
        self._showPreferences = showPreferences
        self.onGo = onGo
        self.onHome = onHome
        self.onBack = onBack
        self.onForward = onForward
        self._showHomeTooltip = showHomeTooltip
        self.homeTooltipMessage = homeTooltipMessage
        self.onHomeTooltipAutoDismiss = onHomeTooltipAutoDismiss
    }

    public var body: some View {
        HStack(spacing: 8) {
            Button(action: onHome) {
                Label("Home", systemImage: "house")
                    .labelStyle(.iconOnly)
            }
            .keyboardShortcut("r", modifiers: [.command])
            .help("Home (Ctrl+R)")
            .accessibilityLabel("Home")
            .accessibilityIdentifier("home-button")

            Button(action: onBack) {
                Label("Back", systemImage: "chevron.left")
                    .labelStyle(.iconOnly)
            }
            .keyboardShortcut("[", modifiers: [.command])
            .help("Back (Ctrl+[)")
            .accessibilityLabel("Back")
            .accessibilityIdentifier("back-button")
            .disabled(!canGoBack)

            Button(action: onForward) {
                Label("Forward", systemImage: "chevron.right")
                    .labelStyle(.iconOnly)
            }
            .keyboardShortcut("]", modifiers: [.command])
            .help("Forward (Ctrl+])")
            .accessibilityLabel("Forward")
            .accessibilityIdentifier("forward-button")
            .disabled(forwardStack.isEmpty)

            TextField("Search or enter an address", text: $url)
                .focused(isURLFocused)
                .onSubmit(onGo)
                .submitLabel(.go)
                .keyboardType(.URL)
                .textContentType(.URL)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled(true)
                .frame(minWidth: 180)
                .frame(maxWidth: .infinity)
                .help("Gopher address (Ctrl+L)")
                .accessibilityLabel("Gopher address")
                .accessibilityIdentifier("url-field")

            Button(action: { showAddBookmark = true }) {
                Label("Add Bookmark", systemImage: "bookmark.fill")
                    .labelStyle(.iconOnly)
            }
            .keyboardShortcut("d", modifiers: [.command])
            .help("Add Bookmark (Ctrl+D)")
            .accessibilityLabel("Add Bookmark")
            .accessibilityIdentifier("add-bookmark-button")
            .disabled(currentHost.isEmpty)

            Button(action: { showBookmarks = true }) {
                Label("Bookmarks", systemImage: "book")
                    .labelStyle(.iconOnly)
            }
            .keyboardShortcut("b", modifiers: [.command, .shift])
            .help("Bookmarks and History (Ctrl+Shift+B)")
            .accessibilityLabel("Bookmarks and History")
            .accessibilityIdentifier("bookmarks-history-button")

            ShareLink(item: shareURL) {
                Label("Share", systemImage: "square.and.arrow.up")
                    .labelStyle(.iconOnly)
            }
            .help("Share")
            .accessibilityLabel("Share")
            .accessibilityIdentifier("share-button")

            Button(action: { showPreferences = true }) {
                Label("Settings", systemImage: "gear")
                    .labelStyle(.iconOnly)
            }
            .keyboardShortcut(",", modifiers: [.command])
            .help("Settings (Ctrl+,)")
            .accessibilityLabel("Settings")
            .accessibilityIdentifier("settings-button")

            Button("Go", action: onGo)
                .keyboardShortcut(.defaultAction)
                .accessibilityIdentifier("go-button")
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .adwaitaStyle("omni-bottom-bar")
    }

    private var shareURL: URL {
        if let pageURL { return pageURL }
        let raw = url.trimmingCharacters(in: .whitespacesAndNewlines)
        if shareThroughProxy {
            return URL(string: "https://gopher.navan.dev/\(raw)") ?? homeURL
        }
        return URL(string: "gopher://\(raw)") ?? homeURL
    }
}
#endif
