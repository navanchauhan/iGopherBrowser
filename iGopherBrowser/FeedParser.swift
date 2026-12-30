//
//  FeedParser.swift
//  iGopherBrowser
//

import Foundation
#if canImport(FoundationXML)
import FoundationXML
#endif

/// Reads the titles and links of an Atom or RSS feed.
final class FeedParser: NSObject, XMLParserDelegate {
    struct Entry: Equatable {
        var title = ""
        var link = ""
    }

    private(set) var entries: [Entry] = []
    private(set) var title = ""
    private var entry: Entry?
    private var text = ""

    static func parse(_ data: Data) -> (title: String, entries: [Entry])? {
        let start = String(decoding: data.prefix(1024), as: UTF8.self)
        guard ["<feed", "<rss", "<rdf:RDF"].contains(where: start.contains) else { return nil }
        let reader = FeedParser()
        let parser = XMLParser(data: data)
        parser.delegate = reader
        // A feed cut short still has useful entries at its start.
        guard parser.parse() || !reader.entries.isEmpty else { return nil }
        return (reader.title, reader.entries)
    }

    func parser(_ parser: XMLParser, didStartElement name: String, namespaceURI: String?,
                qualifiedName: String?, attributes: [String: String] = [:]) {
        text = ""
        switch name {
        case "entry", "item":
            entry = Entry()
        case "link":
            // Atom keeps the address in an attribute. Other links point at comments and the like.
            if let link = attributes["href"], attributes["rel"] ?? "alternate" == "alternate",
               entry?.link.isEmpty == true {
                entry?.link = link
            }
        default: break
        }
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) { text += string }

    func parser(_ parser: XMLParser, foundCDATA block: Data) { text += String(decoding: block, as: UTF8.self) }

    func parser(_ parser: XMLParser, didEndElement name: String, namespaceURI: String?, qualifiedName: String?) {
        let value = text.trimmingCharacters(in: .whitespacesAndNewlines)
        switch name {
        case "title" where entry != nil: entry?.title = value
        case "title" where title.isEmpty: title = value
        case "link" where !value.isEmpty: entry?.link = value
        case "entry", "item":
            if let entry, !entry.link.isEmpty { entries.append(entry) }
            entry = nil
        default: break
        }
    }
}
