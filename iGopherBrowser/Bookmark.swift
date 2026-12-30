//
//  Bookmark.swift
//  iGopherBrowser
//
//  Created by Navan Chauhan on 12/12/23.
//

import Foundation
import SwiftData

@Model
final class Bookmark {
    var id: UUID
    var title: String
    var host: String
    var port: Int
    var selector: String
    var dateAdded: Date

    init(title: String, host: String, port: Int, selector: String) {
        self.id = UUID()
        self.title = title
        self.host = host
        self.port = port
        self.selector = selector
        self.dateAdded = Date()
    }

    var urlString: String {
        GopherLocation(host: host, port: port, selector: selector).displayString
    }

    var gopherURL: String {
        GopherLocation(host: host, port: port, selector: selector).gopherURL.absoluteString
    }
}

/// The Linux beta kept bookmarks and history in the preferences. They move to SwiftData once.
enum LegacyLibrary {
    static let key = "browserArchive.v1"

    private struct Archive: Decodable {
        let bookmarks: [Page]
        let history: [Page]
    }

    private struct Page: Decodable {
        let id: UUID
        let title: String
        let host: String
        let port: Int
        let selector: String
        let dateAdded: Date?
        let visitedAt: Date?
    }

    static func move(into context: ModelContext, from defaults: UserDefaults = .standard) {
        guard !LaunchConfiguration.isUITesting, let data = defaults.data(forKey: key) else { return }
        do {
            let archive = try JSONDecoder().decode(Archive.self, from: data)
            // An earlier launch may have stopped between saving and removing the old data.
            let bookmarkIDs = Set(try context.fetch(FetchDescriptor<Bookmark>()).map(\.id))
            let visitIDs = Set(try context.fetch(FetchDescriptor<HistoryItem>()).map(\.id))
            for page in archive.bookmarks where !bookmarkIDs.contains(page.id) {
                let bookmark = Bookmark(title: page.title, host: page.host, port: page.port, selector: page.selector)
                bookmark.id = page.id
                bookmark.dateAdded = page.dateAdded ?? bookmark.dateAdded
                context.insert(bookmark)
            }
            for page in archive.history where !visitIDs.contains(page.id) {
                let visit = HistoryItem(title: page.title, host: page.host, port: page.port, selector: page.selector)
                visit.id = page.id
                visit.visitedAt = page.visitedAt ?? visit.visitedAt
                context.insert(visit)
            }
            try context.save()
            defaults.removeObject(forKey: key)
            // Corelibs Foundation does not flush preferences by itself.
            defaults.synchronize()
        } catch {
            NSLog("Could not move the saved bookmarks and history: %@", error.localizedDescription)
        }
    }
}
