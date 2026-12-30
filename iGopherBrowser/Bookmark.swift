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

#if os(Linux)
extension Bookmark: Codable {}

// OmniKit's Linux model context holds objects in memory. Keep a local snapshot
// so a normal launch restores the same bookmarks and history across sessions.
struct BrowserArchive: Codable {
    let bookmarks: [Bookmark]
    let history: [HistoryItem]

    private static let key = "browserArchive.v1"

    static func restore(into context: ModelContext, defaults: UserDefaults = .standard) {
        guard !LaunchConfiguration.isUITesting, let data = defaults.data(forKey: key) else { return }
        do {
            let archive = try JSONDecoder().decode(Self.self, from: data)
            for item in archive.bookmarks { context.insert(item) }
            for item in archive.history { context.insert(item) }
        } catch {
            NSLog("Could not restore the browser library: %@", error.localizedDescription)
        }
    }

    static func save(_ context: ModelContext, defaults: UserDefaults = .standard) {
        guard !LaunchConfiguration.isUITesting else { return }
        let archive = Self(bookmarks: context.fetch(Bookmark.self), history: context.fetch(HistoryItem.self))
        do {
            defaults.set(try JSONEncoder().encode(archive), forKey: key)
            // Corelibs Foundation does not flush preferences when GTK quits.
            if !defaults.synchronize() {
                NSLog("Could not flush the browser library to disk.")
            }
        } catch {
            NSLog("Could not save the browser library: %@", error.localizedDescription)
        }
    }
}
#endif
