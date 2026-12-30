import Foundation
import GopherHelpers
import Testing
@testable import iGopherBrowser

@MainActor
struct PageStoreTests {
    private let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    private let page = GopherLocation(host: "example.com", selector: "/phlog")

    @Test("A stored menu reads back with the same rows and links")
    func menuRoundTrip() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let menu = "i  /\\_/\\  \tfake\t(NULL)\t0\r\n1Posts\t/a\tb/\texample.com\t70\r\nhWeb\tURL:https://a.b/\te.com\t70\r\n.\r\n"
        let items = try GopherMenuParser.parse(Data(menu.utf8))
        let store = PageStore(folder: folder)
        store.store(items, for: page)
        let copy = try #require(store.cachedPage(for: page))
        #expect(copy.items.map(\.message) == items.map(\.message))
        #expect(copy.items.map(\.location) == items.map(\.location))
        #expect(abs(copy.savedAt.timeIntervalSinceNow) < 5)
    }

    @Test("Only this user can open the saved pages")
    func privateFolders() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        // An earlier version may have left an open folder behind.
        let visited = folder.appendingPathComponent("Visited")
        try FileManager.default.createDirectory(
            at: visited, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o755])
        _ = PageStore(folder: folder)
        for name in ["Visited", "Kept"] {
            let path = folder.appendingPathComponent(name).path
            let mode = try FileManager.default.attributesOfItem(atPath: path)[.posixPermissions] as? NSNumber
            #expect(mode?.intValue == 0o700)
        }
    }

    @Test("Kept pages survive a relaunch, follow later visits, and go away when removed")
    func keeping() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let file = GopherLocation(host: "example.com", selector: "/a.txt", type: "0")
        PageStore(folder: folder).record(Data("visited".utf8), for: page, title: "Visited")
        try PageStore(folder: folder).keep(Data([1, 0, 10, 2]), for: file, title: "Kept file")

        let store = PageStore(folder: folder)
        #expect(store.kept.map(\.title) == ["Kept file"])
        #expect(store.isKept(file) && !store.isKept(page))
        #expect(store.copy(of: file)?.data == Data([1, 0, 10, 2]))
        #expect(store.copy(of: page)?.data == Data("visited".utf8))

        store.record(Data("newer".utf8), for: file, title: "Other title")
        #expect(store.kept.map(\.title) == ["Kept file"])
        #expect(PageStore(folder: folder).copy(of: file)?.data == Data("newer".utf8))

        store.removeKept(file)
        #expect(!store.isKept(file))
        #expect(PageStore(folder: folder).kept.isEmpty)
        #expect(store.copy(of: file) == nil)
    }

    @Test("Clearing visited pages leaves the ones people keep")
    func clearingVisits() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let kept = GopherLocation(host: "example.com", selector: "/a.txt", type: "0")
        let store = PageStore(folder: folder)
        store.record(Data("visited".utf8), for: page, title: "Visited")
        try store.keep(Data("kept".utf8), for: kept, title: "Kept")
        store.removeVisited()
        #expect(store.copy(of: page) == nil)
        #expect(store.copy(of: kept)?.data == Data("kept".utf8))
        store.record(Data("again".utf8), for: page, title: "Visited")
        #expect(store.copy(of: page)?.data == Data("again".utf8))
    }

    @Test("The same path as a menu and as a file are different copies, but / is the front page")
    func identity() {
        defer { try? FileManager.default.removeItem(at: folder) }
        let store = PageStore(folder: folder)
        store.record(Data("root".utf8), for: GopherLocation(host: "Example.com", selector: "/"), title: "")
        #expect(store.copy(of: GopherLocation(host: "example.com"))?.data == Data("root".utf8))
        store.record(Data("menu".utf8), for: page, title: "")
        #expect(store.copy(of: GopherLocation(host: "example.com", selector: "/phlog", type: "0")) == nil)
    }

    @Test("An unreachable server shows the stored copy, but an error from the server does not")
    func offlineFallback() async throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let store = PageStore(folder: folder)
        let fetcher = StubFetcher()
        fetcher.result = .success(try GopherMenuParser.parse(Data("iHello\t\t\t\r\n".utf8)))
        await BrowserSession(fetcher: fetcher, cache: store).load(page)

        let session = BrowserSession(fetcher: fetcher, cache: store)
        fetcher.result = .failure(GopherNetworkError.cannotConnect("example.com"))
        #expect(await session.load(page))
        #expect(session.items.map(\.message) == ["Hello"])
        #expect(session.savedCopyDate != nil)
        #expect(session.errorMessage == nil)

        fetcher.result = .failure(GopherNetworkError.server("Not found"))
        #expect(await session.load(page) == false)
        #expect(session.items.isEmpty)
        #expect(session.savedCopyDate == nil)
        #expect(session.errorMessage != nil)

        // The next answer from the server clears the notice.
        fetcher.result = .success([])
        await session.load(page)
        #expect(session.savedCopyDate == nil)
    }

    @Test("Back and Forward use memory and ask the server only when there is no copy")
    func instantBack() async {
        let fetcher = StubFetcher()
        let session = BrowserSession(fetcher: fetcher)
        let next = GopherLocation(host: "example.com", selector: "/next")
        fetcher.result = .success([page.item(title: "One")])
        await session.load(page)
        session.rowAppeared(0)
        await session.load(next)
        #expect(fetcher.count == 2)
        await session.goBack()
        #expect(session.currentLocation == page)
        #expect(session.scrollTarget?.row == 0)
        await session.goForward()
        #expect(session.currentLocation == next)
        #expect(fetcher.count == 2)
        // Opening a link again or reloading asks the server.
        await session.load(page)
        #expect(fetcher.count == 3)
    }

    @Test("Opening a kept page does not contact the server")
    func opensKept() async throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let store = PageStore(folder: folder)
        try store.keep(Data("iKept\t\t\t\r\n".utf8), for: page, title: "Kept")
        let fetcher = StubFetcher()
        let session = BrowserSession(fetcher: fetcher, cache: store)
        await session.load(page, from: .kept)
        #expect(session.items.map(\.message) == ["Kept"])
        #expect(fetcher.count == 0)
    }

    @Test("Exports the page as text with numbered links")
    func export() throws {
        let items = try GopherMenuParser.parse(Data(
            "i /\\ art\t\t\t\r\n0Read me\t/r.txt\texample.com\t70\r\nhWeb\tURL:https://a.b/\texample.com\t70\r\n".utf8))
        #expect(PageExport.text(items, from: page) == """
             /\\ art
            [1] Read me
            [2] Web

            Source: gopher://example.com:70/1/phlog

            Links:
            [1] gopher://example.com:70/0/r.txt
            [2] https://a.b/

            """)
        #expect(PageExport.fileName("example.com/a:b") == "example.com-a-b.txt")
        #expect(PageExport.fileName("../") == "page.txt")
    }

    @Test("Menus that links call text files show their words")
    func menuServedAsText() throws {
        let menu = Data("iWelcome\tfake\t(NULL)\t0\r\n1Posts\t/posts\texample.com\t70\r\n.\r\n".utf8)
        let file = try GopherFileLoader.loadedFile(from: menu, displayName: "a", parsedTypeIsText: true)
        let shown = file.textChunks.map(\.text).joined(separator: "\n")
        #expect(shown.hasPrefix("Welcome\nPosts"))
        #expect(!shown.contains("example.com"))
        // Tables with tabs are not menus.
        let table = try GopherFileLoader.loadedFile(
            from: Data("Total\t1\t2\t3\nNotes about it\n".utf8), displayName: "a", parsedTypeIsText: true)
        #expect(table.textChunks.map(\.text).joined().hasPrefix("Total"))
    }

    private final class StubFetcher: GopherFetching {
        var result: Result<[GopherItem], Error> = .success([])
        var count = 0

        func fetch(_ location: GopherLocation) async throws -> [GopherItem] {
            count += 1
            return try result.get()
        }
    }
}
