//
//  Following.swift
//  iGopherBrowser
//

import Foundation
import GopherHelpers
import Observation

/// A page people follow to hear about new posts.
struct FollowedPage: Codable, Equatable, Identifiable, Sendable {
    /// Something that appeared on the page since the last visit.
    struct Post: Codable, Hashable, Identifiable, Sendable {
        var title: String
        var url: String
        var id: String { url }
    }

    var title: String
    var host: String
    var port: Int
    var selector: String
    var type: String
    var checkedAt: Date?
    /// Why the last check failed.
    var problem: String?
    var newPosts: [Post] = []
    /// The links found so far, oldest first, so that only unknown ones count as new.
    var seen: [String] = []
    /// The text of a page without links.
    var digest: String?

    var id: String { location.storageKey }
    var location: GopherLocation {
        GopherLocation(host: host, port: port, selector: selector, type: type.first ?? "1")
    }

    private static let seenLimit = 5_000
    /// A site that moves everything would otherwise list every page again.
    private static let postLimit = 50

    init(_ location: GopherLocation, title: String) {
        self.title = title
        host = location.host
        port = location.port
        selector = location.selector
        type = String(location.type)
    }

    /// Compares the page with what was there before, and returns the posts that are new.
    mutating func update(with content: PageContent, at date: Date) -> [Post] {
        let isFirst = checkedAt == nil
        checkedAt = date
        problem = nil

        guard !content.posts.isEmpty else {
            let changed = digest != nil && digest != content.digest
            digest = content.digest
            let post = Post(title: "Page updated", url: location.gopherURL.absoluteString)
            guard changed, !isFirst, !newPosts.contains(post) else { return [] }
            newPosts.insert(post, at: 0)
            return [post]
        }

        let known = Set(seen)
        var added = Set<String>()
        let found = content.posts.filter { !known.contains($0.url) && added.insert($0.url).inserted }
        seen = Array((seen + found.map(\.url)).suffix(Self.seenLimit))
        guard !isFirst else { return [] }
        let posts = Array(found.prefix(Self.postLimit))
        newPosts = Array((posts + newPosts).prefix(Self.postLimit))
        return posts
    }
}

/// The parts of a page that matter for finding new posts.
struct PageContent: Equatable, Sendable {
    var posts: [FollowedPage.Post] = []
    var digest = ""

    init(items: [GopherItem]) {
        posts = items.compactMap { item in
            switch item.parsedItemType {
            case .info, .error, .search, .telnet, .tn3270Session, .nameserver: return nil
            default: break
            }
            let title = item.message.trimmingCharacters(in: .whitespaces)
            let url = item.selector.hasPrefix("URL:")
                ? String(item.selector.dropFirst(4)) : item.location.gopherURL.absoluteString
            return .init(title: title.isEmpty ? url : title, url: url)
        }
        digest = stableHash(items.map(\.message).joined(separator: "\n"))
    }

    init(_ data: Data, at location: GopherLocation) throws {
        if location.type == "1" || location.type == "7" {
            self.init(items: try GopherMenuParser.parse(data))
            return
        }
        self.init(items: [])
        digest = stableHash(String(decoding: data, as: UTF8.self))
        posts = (FeedParser.parse(data)?.entries ?? []).compactMap { entry in
            guard let url = Self.address(entry.link, from: location) else { return nil }
            return .init(title: entry.title.isEmpty ? url : entry.title, url: url)
        }
    }

    /// Feeds on Gopher often link to their own server with just a path.
    private static func address(_ link: String, from page: GopherLocation) -> String? {
        if link.contains("://") { return URL(string: link)?.absoluteString }
        guard link.hasPrefix("/") else { return nil }
        let name = link.split(separator: "/").last.map(String.init) ?? ""
        let type = name.contains(".") && !link.hasSuffix("/")
            ? fileTypeToGopherItem(fileType: getFileType(fileExtension: (name as NSString).pathExtension)) : "1"
        return GopherLocation(host: page.host, port: page.port, selector: link, type: type.first ?? "1")
            .gopherURL.absoluteString
    }
}

/// The pages people follow, saved between launches.
@MainActor
@Observable
final class FollowingStore {
    static let shared = FollowingStore()

    typealias Load = @Sendable (GopherLocation) async throws -> Data

    private(set) var pages: [FollowedPage] = []
    private(set) var isChecking = false

    var newPostCount: Int { pages.reduce(0) { $0 + $1.newPosts.count } }

    @ObservationIgnored private let file: URL
    @ObservationIgnored private let load: Load

    init(file: URL? = nil, load: @escaping Load = { try await GopherNetwork.data(for: $0, purpose: .check) }) {
        self.load = load
        self.file = file ?? (LaunchConfiguration.temporaryFolder ?? PageStore.folder(.applicationSupportDirectory))
            .appendingPathComponent("Following.json")
        if let data = try? Data(contentsOf: self.file),
           let pages = try? JSONDecoder().decode([FollowedPage].self, from: data) {
            self.pages = pages
        }
        if LaunchConfiguration.notifiesAboutPosts, pages.isEmpty {
            pages = [FollowedPage(GopherLocation(host: "127.0.0.1", port: 9), title: "Followed")]
        }
    }

    func isFollowing(_ location: GopherLocation) -> Bool {
        pages.contains { $0.id == location.storageKey }
    }

    /// Follows a page that is on screen. What it shows now does not count as new.
    func follow(_ location: GopherLocation, title: String, content: PageContent?) {
        guard !isFollowing(location) else { return }
        var page = FollowedPage(location, title: title)
        if let content { _ = page.update(with: content, at: Date()) }
        pages.append(page)
        save()
    }

    func unfollow(_ location: GopherLocation) {
        pages.removeAll { $0.id == location.storageKey }
        save()
    }

    func rename(_ location: GopherLocation, to title: String) {
        change(location) { $0.title = title }
    }

    /// Opening a page or a post means it is no longer new.
    func markRead(_ location: GopherLocation) {
        let url = location.gopherURL.absoluteString
        let isRead = pages.contains { page in
            !page.newPosts.isEmpty && (page.id == location.storageKey || page.newPosts.contains { $0.url == url })
        }
        guard isRead else { return }
        for index in pages.indices {
            if pages[index].id == location.storageKey {
                pages[index].newPosts = []
            } else {
                pages[index].newPosts.removeAll { $0.url == url }
            }
        }
        save()
    }

    func markRead(url: String) {
        guard pages.contains(where: { $0.newPosts.contains { $0.url == url } }) else { return }
        for index in pages.indices { pages[index].newPosts.removeAll { $0.url == url } }
        save()
    }

    func markAllRead() {
        for index in pages.indices { pages[index].newPosts = [] }
        save()
    }

    /// Looks for new posts on every page not checked within `age` seconds, a few at a time.
    /// Pages that waited longest go first, because the system can end a background check early.
    @discardableResult
    func check(olderThan age: TimeInterval = 0) async -> [(page: FollowedPage, posts: [FollowedPage.Post])] {
        guard !isChecking else { return [] }
        isChecking = true
        defer { isChecking = false }

        let now = Date()
        var waiting = pages
            .filter { now.timeIntervalSince($0.checkedAt ?? .distantPast) >= age }
            .sorted { ($0.checkedAt ?? .distantPast) < ($1.checkedAt ?? .distantPast) }
            .map(\.location)[...]
        var news: [(page: FollowedPage, posts: [FollowedPage.Post])] = []
        let load = self.load

        await withTaskGroup(of: (GopherLocation, Result<PageContent, Error>).self) { group in
            func startNext() {
                guard !Task.isCancelled, let location = waiting.popFirst() else { return }
                group.addTask {
                    do {
                        return (location, .success(try PageContent(try await load(location), at: location)))
                    } catch {
                        return (location, .failure(error))
                    }
                }
            }
            for _ in 0..<4 { startNext() }
            for await (location, result) in group {
                switch result {
                case .success(let content):
                    change(location) { page in
                        let posts = page.update(with: content, at: Date())
                        if !posts.isEmpty { news.append((page, posts)) }
                    }
                case .failure(let error):
                    if !(error is CancellationError), !Task.isCancelled {
                        change(location) { $0.problem = error.localizedDescription }
                    }
                }
                startNext()
            }
        }
        return news
    }

    private func change(_ location: GopherLocation, _ body: (inout FollowedPage) -> Void) {
        guard let index = pages.firstIndex(where: { $0.id == location.storageKey }) else { return }
        body(&pages[index])
        save()
    }

    private func save() {
        do {
            try FileManager.default.createDirectory(
                at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try JSONEncoder().encode(pages).write(to: file, options: .atomic)
            // Linux lets other users read new files.
            try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: file.path)
        } catch {
            NSLog("Could not save followed pages: %@", error.localizedDescription)
        }
    }
}
