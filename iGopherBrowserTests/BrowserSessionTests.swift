import Foundation
import GopherHelpers
import Testing
@testable import iGopherBrowser

@MainActor
struct BrowserSessionTests {
    @Test("Forward uses the forward stack, not the back stack")
    func forwardUsesForwardStack() async {
        let fetcher = MockGopherFetcher(itemsBySelector: [
            "/": [FixtureItems.directory("About", selector: "/about")],
            "/about": [FixtureItems.info("About page")]
        ])
        let session = BrowserSession(fetcher: fetcher)

        await session.load(GopherLocation(host: "example.com", selector: "/"))
        await session.load(GopherLocation(host: "example.com", selector: "/about"))
        await session.goBack()
        await session.goForward()

        #expect(session.currentLocation?.selector == "/about")
        #expect(session.forwardStack.isEmpty)
    }

    @Test("Search selector without query opens search prompt instead of fetching")
    func searchWithoutQueryOpensPrompt() async {
        let fetcher = MockGopherFetcher(itemsBySelector: [:])
        let session = BrowserSession(fetcher: fetcher)

        await session.load(GopherLocation(host: "example.com", selector: "/search", type: "7"))

        #expect(session.searchContext == SearchContext(host: "example.com", port: 70, selector: "/search"))
        #expect(session.items.isEmpty)
        #expect(fetcher.requestedSelectors.isEmpty)
    }

    @Test("Selectors reach the server unchanged, even ones that look like a search")
    func exactSelectors() async {
        let fetcher = MockGopherFetcher(itemsBySelector: [:])
        let session = BrowserSession(fetcher: fetcher)
        let selectors = ["", "about", "/search", "/a%20b", "/v2\tcats"]
        for selector in selectors {
            await session.load(GopherLocation(host: "example.com", selector: selector))
        }
        #expect(fetcher.requestedSelectors == selectors)
        #expect(session.searchContext == nil)
    }

    @Test("Newer navigation wins over stale responses")
    func newerNavigationWins() async {
        let fetcher = MockGopherFetcher(
            itemsBySelector: [
                "/slow": [FixtureItems.info("Slow")],
                "/fast": [FixtureItems.info("Fast")]
            ],
            delayedSelectors: ["/slow"]
        )
        let session = BrowserSession(fetcher: fetcher)

        let slow = Task {
            await session.load(GopherLocation(host: "example.com", selector: "/slow"))
        }
        try? await Task.sleep(for: .milliseconds(10))
        await session.load(GopherLocation(host: "example.com", selector: "/fast"))
        _ = await slow.value

        #expect(session.items.map(\.message) == ["Fast"])
        #expect(session.currentLocation?.selector == "/fast")
    }

    @Test("Cancelling navigation keeps the last committed page")
    func cancelledNavigation() async {
        let fetcher = MockGopherFetcher(
            itemsBySelector: ["/": [FixtureItems.info("Home")]],
            delayedSelectors: ["/slow"]
        )
        let session = BrowserSession(fetcher: fetcher)
        let home = GopherLocation(host: "example.com", selector: "/")
        await session.load(home)
        let transfer = Task {
            await session.load(GopherLocation(host: "example.com", selector: "/slow"))
        }
        for _ in 0..<100 where !session.isLoading { await Task.yield() }
        #expect(session.isLoading)
        transfer.cancel()
        let succeeded = await transfer.value
        #expect(!succeeded)
        #expect(session.isLoading == false)
        #expect(session.errorMessage == nil)
        #expect(session.items.map(\.message) == ["Home"])
        #expect(session.urlText == home.displayString)
        #expect(session.backwardStack == [home])
    }

    @Test("A failed forward request can be retried without losing navigation history")
    func failedForwardRetry() async {
        let fetcher = MockGopherFetcher(itemsBySelector: [:])
        // Without pages in memory, Back and Forward need the server.
        let session = BrowserSession(fetcher: fetcher, snapshotLimit: 0)
        let home = GopherLocation(host: "example.com", selector: "/")
        let next = GopherLocation(host: "example.com", selector: "/next")
        await session.load(home)
        await session.load(next)
        await session.goBack()
        fetcher.throwingSelectors = [next.selector]
        let succeeded = await session.goForward()
        #expect(!succeeded)
        #expect(session.backwardStack == [home])
        #expect(session.forwardStack == [next])
        fetcher.throwingSelectors = []
        await session.goForward()
        #expect(session.backwardStack == [home, next])
        #expect(session.forwardStack.isEmpty)
        #expect(session.errorMessage == nil)
    }

    @Test("No-op cache leaves fetching behavior unchanged")
    func noCacheDoesNotChangeBehavior() async {
        let fetcher = MockGopherFetcher(itemsBySelector: [
            "/": [FixtureItems.info("Fresh")]
        ])
        let session = BrowserSession(fetcher: fetcher, cache: NoGopherResponseCache())

        await session.load(GopherLocation(host: "example.com", selector: "/"))

        #expect(session.items.map(\.message) == ["Fresh"])
    }

    @Test("Back returns to the only visited page after a failed request")
    func backAfterError() async {
        let fetcher = MockGopherFetcher(itemsBySelector: ["/": [FixtureItems.info("Home")]],
                                        throwingSelectors: ["/broken"])
        let session = BrowserSession(fetcher: fetcher)
        await session.load(GopherLocation(host: "example.com", selector: "/"))
        #expect(!session.canGoBack)
        await session.load(GopherLocation(host: "example.com", selector: "/broken"))
        #expect(session.canGoBack)
        await session.goBack()
        #expect(session.items.map(\.message) == ["Home"])
        #expect(!session.canGoBack)
    }

    @Test("Fetch errors clear items and expose an error state")
    func fetchErrorClearsItems() async {
        let fetcher = MockGopherFetcher(itemsBySelector: [:], throwingSelectors: ["/broken"])
        let session = BrowserSession(fetcher: fetcher)

        await session.load(GopherLocation(host: "example.com", selector: "/broken"))

        #expect(session.items.isEmpty)
        #expect(session.errorMessage?.isEmpty == false)
        #expect(session.isLoading == false)
    }

    @Test("Reloading host root replaces sidebar children instead of duplicating")
    func rootReloadReplacesSidebarChildren() async {
        let fetcher = MockGopherFetcher(itemsBySelector: [
            "/": [
                FixtureItems.directory("Posts", selector: "/posts"),
                FixtureItems.search("Search Server", selector: "/search")
            ]
        ])
        let session = BrowserSession(fetcher: fetcher)

        await session.load(GopherLocation(host: "example.com", selector: "/"))
        await session.load(GopherLocation(host: "example.com", selector: "/"))

        #expect(session.hosts.count == 1)
        #expect(session.hosts.first?.children?.map(\.message) == ["Posts", "Search Server"])
    }
}

private enum FixtureItems {
    static func info(_ message: String) -> GopherItem {
        var item = GopherItem(rawLine: "i\(message)\tfake\tlocalhost\t70")
        item.message = message
        return item
    }

    static func directory(_ message: String, selector: String) -> GopherItem {
        var item = GopherItem(rawLine: "1\(message)\t\(selector)\texample.com\t70")
        item.parsedItemType = getGopherFileType(item: String(item.rawLine.prefix(1)))
        item.message = message
        item.host = "example.com"
        item.port = 70
        item.selector = selector
        return item
    }

    static func search(_ message: String, selector: String) -> GopherItem {
        var item = GopherItem(rawLine: "7\(message)\t\(selector)\texample.com\t70")
        item.parsedItemType = getGopherFileType(item: String(item.rawLine.prefix(1)))
        item.message = message
        item.host = "example.com"
        item.port = 70
        item.selector = selector
        return item
    }
}

private final class MockGopherFetcher: GopherFetching {
    var itemsBySelector: [String: [GopherItem]]
    var delayedSelectors: Set<String>
    var throwingSelectors: Set<String>
    private(set) var requestedSelectors: [String] = []

    init(
        itemsBySelector: [String: [GopherItem]],
        delayedSelectors: Set<String> = [],
        throwingSelectors: Set<String> = []
    ) {
        self.itemsBySelector = itemsBySelector
        self.delayedSelectors = delayedSelectors
        self.throwingSelectors = throwingSelectors
    }

    func fetch(_ location: GopherLocation) async throws -> [GopherItem] {
        requestedSelectors.append(location.selector)
        if throwingSelectors.contains(location.selector) {
            throw URLError(.cannotConnectToHost)
        }
        if delayedSelectors.contains(location.selector) {
            try? await Task.sleep(for: .milliseconds(100))
        }
        return itemsBySelector[location.selector] ?? []
    }
}
