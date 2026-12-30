#if os(iOS)
import SwiftData
import SwiftUI

/// Quick access to saved pages and recent visits on a spacious display.
struct BrowserLibrarySidebar: View {
    @Query(sort: \Bookmark.dateAdded, order: .reverse) private var bookmarks: [Bookmark]
    @Query(sort: \HistoryItem.visitedAt, order: .reverse) private var history: [HistoryItem]

    @State private var recentVisits: [HistoryItem] = []

    var onSelect: (GopherNode) -> Void
    var onOpen: (GopherLocation, PageSource) -> Void
    @State private var following = FollowingStore.shared
    @State private var pageStore = PageStore.shared

    var body: some View {
        List {
            Section("Bookmarks") {
                if bookmarks.isEmpty {
                    Text("Choose More > Add Bookmark to save a page.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
                ForEach(bookmarks) { bookmark in
                    Button {
                        open(host: bookmark.host, port: bookmark.port, selector: bookmark.selector)
                    } label: {
                        Label {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(bookmark.title)
                                    .foregroundStyle(.primary)
                                Text(bookmark.host)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        } icon: {
                            Image(systemName: "bookmark")
                        }
                    }
                    .accessibilityIdentifier("sidebar-bookmark-row")
                }
            }

            if !following.pages.isEmpty {
                Section("Following") {
                    FollowedPagesRows { onOpen($0, .network) }
                }
            }

            if !pageStore.kept.isEmpty {
                Section("Offline") {
                    ForEach(pageStore.kept.prefix(10)) { page in
                        Button { onOpen(page.location, .kept) } label: {
                            Label {
                                Text(page.title)
                                    .foregroundStyle(.primary)
                                    .lineLimit(2)
                            } icon: {
                                Image(systemName: "arrow.down.circle")
                            }
                        }
                        .accessibilityIdentifier("sidebar-kept-row")
                    }
                }
            }

            Section("Recent Visits") {
                if recentVisits.isEmpty {
                    Text("Pages you visit will appear here.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
                ForEach(recentVisits) { visit in
                    Button {
                        open(host: visit.host, port: visit.port, selector: visit.selector)
                    } label: {
                        Label {
                            Text(visit.title)
                                .foregroundStyle(.primary)
                                .lineLimit(2)
                        } icon: {
                            Image(systemName: "clock")
                        }
                    }
                    .accessibilityIdentifier("sidebar-history-row")
                }
            }
        }
        .onChange(of: history, initial: true) { _, visits in
            recentVisits = HistoryItem.recentUniqueVisits(from: visits, limit: 10)
        }
        .listStyle(.sidebar)
        .refreshable { await following.check() }
        .accessibilityIdentifier("library-sidebar")
        .navigationTitle("Library")
        .navigationSplitViewColumnWidth(min: 240, ideal: 280, max: 340)
    }

    private func open(host: String, port: Int, selector: String) {
        onSelect(GopherNode(host: host, port: port, selector: selector, item: nil))
    }
}
#endif
