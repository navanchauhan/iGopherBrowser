import Foundation
import GopherHelpers
import Testing
@testable import iGopherBrowser

@MainActor
struct FollowingTests {
    private let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".json")
    private let phlog = GopherLocation(host: "example.com", selector: "/phlog")

    private func menu(_ posts: String...) -> Data {
        Data((["iMy phlog\t\t\t"] + posts.map { "0\($0)\t/phlog/\($0).txt\texample.com\t70" })
            .joined(separator: "\r\n").utf8)
    }

    @Test("Only links that appear after following count as new")
    func newPosts() async throws {
        defer { try? FileManager.default.removeItem(at: file) }
        let server = Server(menu("one"))
        let store = FollowingStore(file: file) { try server.answer($0) }
        store.follow(phlog, title: "Phlog", content: try PageContent(menu("one"), at: phlog))
        #expect(await store.check().isEmpty)

        server.data = menu("three", "two", "one")
        let news = await store.check()
        #expect(news.count == 1)
        #expect(news.first?.posts.map(\.title) == ["three", "two"])
        #expect(store.newPostCount == 2)
        // The same posts are announced once, and an old one that comes back is not new.
        #expect(await store.check().isEmpty)
        server.data = menu("two")
        #expect(await store.check().isEmpty)
        server.data = menu("three", "two", "one")
        #expect(await store.check().isEmpty)

        let saved = FollowingStore(file: file) { try server.answer($0) }
        #expect(saved.pages == store.pages)
        #expect(saved.newPostCount == 2)
        let mode = try FileManager.default.attributesOfItem(atPath: file.path)[.posixPermissions] as? NSNumber
        #expect(mode?.intValue == 0o600)
        saved.markRead(GopherLocation(host: "example.com", selector: "/phlog/two.txt", type: "0"))
        #expect(saved.pages[0].newPosts.map(\.title) == ["three"])
        saved.markRead(phlog)
        #expect(saved.newPostCount == 0)
        saved.unfollow(phlog)
        #expect(FollowingStore(file: file).pages.isEmpty)
    }

    @Test("A page followed before it loaded learns its links on the first check")
    func firstCheck() async {
        defer { try? FileManager.default.removeItem(at: file) }
        let server = Server(menu("one", "two"))
        let store = FollowingStore(file: file) { try server.answer($0) }
        store.follow(phlog, title: "Phlog", content: nil)
        #expect(await store.check().isEmpty)
        #expect(store.newPostCount == 0)
        server.data = menu("three", "one", "two")
        #expect(await store.check().first?.posts.map(\.title) == ["three"])
    }

    @Test("A failed check keeps what is known and says why")
    func failure() async throws {
        defer { try? FileManager.default.removeItem(at: file) }
        let server = Server(nil)
        let store = FollowingStore(file: file) { try server.answer($0) }
        store.follow(phlog, title: "Phlog", content: try PageContent(menu("one"), at: phlog))
        #expect(await store.check().isEmpty)
        #expect(store.pages[0].problem != nil)
        server.data = menu("two", "one")
        #expect(await store.check().first?.posts.map(\.title) == ["two"])
        #expect(store.pages[0].problem == nil)
    }

    @Test("Pages checked a moment ago are left alone")
    func age() async throws {
        defer { try? FileManager.default.removeItem(at: file) }
        let server = Server(menu("one"))
        let store = FollowingStore(file: file) { try server.answer($0) }
        for name in ["a", "b", "c", "d", "e", "f"] {
            store.follow(GopherLocation(host: "example.com", selector: name), title: name, content: nil)
        }
        await store.check(olderThan: 600)
        #expect(server.count == 6)
        await store.check(olderThan: 600)
        #expect(server.count == 6)
    }

    @Test("A page without links counts as one post when its words change")
    func textPage() throws {
        let plan = GopherLocation(host: "example.com", selector: "/plan.txt", type: "0")
        var page = FollowedPage(plan, title: "Plan")
        let now = Date()
        #expect(page.update(with: try PageContent(Data("today".utf8), at: plan), at: now).isEmpty)
        #expect(page.update(with: try PageContent(Data("today".utf8), at: plan), at: now).isEmpty)
        #expect(page.update(with: try PageContent(Data("tomorrow".utf8), at: plan), at: now).count == 1)
        #expect(page.update(with: try PageContent(Data("later".utf8), at: plan), at: now).isEmpty)
        #expect(page.newPosts.map(\.url) == [plan.gopherURL.absoluteString])
    }

    @Test("Reads Atom and RSS feeds, with full or relative links")
    func feeds() throws {
        let feed = GopherLocation(host: "example.com", selector: "/feed.xml", type: "0")
        let atom = """
            <?xml version="1.0"?><feed xmlns="http://www.w3.org/2005/Atom"><title>Log</title>
            <link href="gopher://example.com/"/>
            <entry><title>One &amp; two</title><link rel="replies" href="/c"/><link href="/one.txt"/></entry>
            <entry><title>Dir</title><link rel="alternate" href="gopher://example.com/1/dir"/></entry></feed>
            """
        #expect(FeedParser.parse(Data(atom.utf8))?.title == "Log")
        #expect(try PageContent(Data(atom.utf8), at: feed).posts == [
            .init(title: "One & two", url: "gopher://example.com:70/0/one.txt"),
            .init(title: "Dir", url: "gopher://example.com/1/dir"),
        ])
        let rss = """
            <rss version="2.0"><channel><title>Log</title><link>gopher://e/</link>
            <item><title><![CDATA[A <b>]]></title><link>https://e.com/a</link></item>
            <item><title>No link</title></item></channel></rss>
            """
        #expect(try PageContent(Data(rss.utf8), at: feed).posts == [.init(title: "A <b>", url: "https://e.com/a")])
        #expect(FeedParser.parse(Data("just text".utf8)) == nil)
    }

    #if !os(Linux)
    @Test("Notifications name the page and open the post")
    func notifications() {
        let page = FollowedPage(phlog, title: "Phlog")
        let one = PostNotifications.request(for: page, posts: [.init(title: "Hi", url: "gopher://e/0/hi")]).content
        #expect(one.title == "Phlog")
        #expect(one.body == "Hi")
        #expect(one.userInfo["url"] as? String == "gopher://e/0/hi")
        let posts = (1...5).map { FollowedPage.Post(title: "P\($0)", url: "gopher://e/0/\($0)") }
        let many = PostNotifications.request(for: page, posts: posts).content
        #expect(many.body == "5 new posts: P1, P2, P3")
        #expect(many.userInfo["url"] as? String == phlog.gopherURL.absoluteString)
    }
    #endif

    private final class Server: @unchecked Sendable {
        private let lock = NSLock()
        private var stored: Data?
        private var requests = 0

        nonisolated init(_ data: Data?) { stored = data }

        nonisolated var data: Data? {
            get { lock.withLock { stored } }
            set { lock.withLock { stored = newValue } }
        }
        nonisolated var count: Int { lock.withLock { requests } }

        nonisolated func answer(_ location: GopherLocation) throws -> Data {
            try lock.withLock {
                requests += 1
                guard let stored else { throw URLError(.timedOut) }
                return stored
            }
        }
    }
}
