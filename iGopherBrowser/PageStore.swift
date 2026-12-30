//
//  PageStore.swift
//  iGopherBrowser
//

import Foundation
import GopherHelpers
import Observation

/// A page someone kept to read offline.
struct SavedPage: Codable, Hashable, Identifiable, Sendable {
    var title: String
    var host: String
    var port: Int
    var selector: String
    var type: String
    var savedAt: Date

    var id: String { location.storageKey }
    var location: GopherLocation {
        GopherLocation(host: host, port: port, selector: selector, type: type.first ?? "1")
    }
}

/// Copies of pages on this device. Visited pages are only a fallback for when a server can't
/// be reached, so old ones are removed. Pages people keep stay until they remove them.
@MainActor
@Observable
final class PageStore: GopherResponseCaching {
    static let shared = PageStore()

    private static let visitedLimit = (files: 500, bytes: 50 * 1_048_576, fileBytes: 5 * 1_048_576)

    /// Newest first.
    private(set) var kept: [SavedPage] = []

    @ObservationIgnored private let visitedFolder: URL
    @ObservationIgnored private let keptFolder: URL
    @ObservationIgnored private var writesUntilCleanup = 0

    init(folder: URL? = nil) {
        let files = FileManager.default
        if let folder = folder ?? LaunchConfiguration.temporaryFolder {
            visitedFolder = folder.appendingPathComponent("Visited", isDirectory: true)
            keptFolder = folder.appendingPathComponent("Kept", isDirectory: true)
        } else {
            visitedFolder = Self.folder(.cachesDirectory).appendingPathComponent("Pages", isDirectory: true)
            keptFolder = Self.folder(.applicationSupportDirectory).appendingPathComponent("Pages", isDirectory: true)
        }
        for folder in [visitedFolder, keptFolder] {
            try? Self.createPrivateFolder(folder)
        }
        kept = ((try? files.contentsOfDirectory(at: keptFolder, includingPropertiesForKeys: nil)) ?? [])
            .compactMap { Self.read($0)?.page }
            .sorted { $0.savedAt > $1.savedAt }
    }

    /// Creates a folder only this user can open, since its files show what they read.
    static func createPrivateFolder(_ folder: URL) throws {
        let files = FileManager.default
        try files.createDirectory(at: folder, withIntermediateDirectories: true)
        try files.setAttributes([.posixPermissions: 0o700], ofItemAtPath: folder.path)
    }

    /// The app's own folder. Linux shares these folders between apps.
    static func folder(_ directory: FileManager.SearchPathDirectory) -> URL {
        let base = FileManager.default.urls(for: directory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        return base.appendingPathComponent("iGopherBrowser", isDirectory: true)
    }

    func isKept(_ location: GopherLocation) -> Bool {
        kept.contains { $0.id == location.storageKey }
    }

    func keep(_ data: Data, for location: GopherLocation, title: String) throws {
        let page = Self.page(location, title: title)
        try Self.write(data, page, to: file(location, in: keptFolder))
        kept.removeAll { $0.id == page.id }
        kept.insert(page, at: 0)
    }

    func removeKept(_ location: GopherLocation) {
        try? FileManager.default.removeItem(at: file(location, in: keptFolder))
        kept.removeAll { $0.id == location.storageKey }
    }

    /// Forgets every visited page. Pages people chose to keep stay.
    func removeVisited() {
        let files = FileManager.default
        for file in (try? files.contentsOfDirectory(at: visitedFolder, includingPropertiesForKeys: nil)) ?? [] {
            try? files.removeItem(at: file)
        }
    }

    /// Remembers what a server just sent, and brings a kept copy up to date.
    func record(_ data: Data, for location: GopherLocation, title: String) {
        if let old = kept.first(where: { $0.id == location.storageKey }) {
            try? keep(data, for: location, title: old.title)
            return
        }
        guard data.count <= Self.visitedLimit.fileBytes else { return }
        try? Self.write(data, Self.page(location, title: title), to: file(location, in: visitedFolder))
        writesUntilCleanup -= 1
        if writesUntilCleanup < 0 {
            writesUntilCleanup = 50
            removeOldVisits()
        }
    }

    func copy(of location: GopherLocation) -> (data: Data, savedAt: Date)? {
        for folder in [keptFolder, visitedFolder] {
            if let (page, data) = Self.read(file(location, in: folder)), page.id == location.storageKey {
                return (data, page.savedAt)
            }
        }
        return nil
    }

    // MARK: Menus

    func cachedPage(for location: GopherLocation) -> CachedPage? {
        guard let copy = copy(of: location), let items = try? GopherMenuParser.parse(copy.data) else { return nil }
        return CachedPage(items: items, savedAt: copy.savedAt)
    }

    func store(_ items: [GopherItem], for location: GopherLocation) {
        record(Self.menuData(items), for: location, title: location.title)
    }

    /// The lines of a menu, which parse back into the same items.
    static func menuData(_ items: [GopherItem]) -> Data {
        Data(items.map { $0.rawLine + "\r\n" }.joined().utf8)
    }

    // MARK: Files

    private func removeOldVisits() {
        let keys: Set<URLResourceKey> = [.contentModificationDateKey, .fileSizeKey]
        let files = ((try? FileManager.default.contentsOfDirectory(
            at: visitedFolder, includingPropertiesForKeys: Array(keys))) ?? [])
            .map { url -> (url: URL, date: Date, size: Int) in
                let values = try? url.resourceValues(forKeys: keys)
                return (url, values?.contentModificationDate ?? .distantPast, values?.fileSize ?? 0)
            }
            .sorted { $0.date > $1.date }
        var bytes = 0
        for (index, file) in files.enumerated() {
            bytes += file.size
            if index >= Self.visitedLimit.files || bytes > Self.visitedLimit.bytes {
                try? FileManager.default.removeItem(at: file.url)
            }
        }
    }

    private func file(_ location: GopherLocation, in folder: URL) -> URL {
        folder.appendingPathComponent(stableHash(location.storageKey) + ".page")
    }

    private static func page(_ location: GopherLocation, title: String) -> SavedPage {
        SavedPage(title: title, host: location.host, port: location.port, selector: location.selector,
                  type: String(location.type), savedAt: Date())
    }

    // One line of JSON about the page, then the page itself.
    private static func write(_ data: Data, _ page: SavedPage, to file: URL) throws {
        try (JSONEncoder().encode(page) + Data([10]) + data).write(to: file, options: .atomic)
    }

    private static func read(_ file: URL) -> (page: SavedPage, data: Data)? {
        guard let contents = try? Data(contentsOf: file), let end = contents.firstIndex(of: 10),
              let page = try? JSONDecoder().decode(SavedPage.self, from: contents[..<end]) else { return nil }
        return (page, Data(contents[(end + 1)...]))
    }
}

/// The same for every launch, unlike `hashValue`.
nonisolated func stableHash(_ text: String) -> String {
    let hash = text.utf8.reduce(UInt64(0xcbf2_9ce4_8422_2325)) { ($0 ^ UInt64($1)) &* 0x100_0000_01b3 }
    return String(hash, radix: 16)
}
