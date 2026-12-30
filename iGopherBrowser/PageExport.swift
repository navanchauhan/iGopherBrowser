//
//  PageExport.swift
//  iGopherBrowser
//

import Foundation
import GopherHelpers

enum PageExport {
    /// The page as plain text. Links get numbers, and their addresses follow at the end, so
    /// drawings and columns stay as they are.
    static func text(_ items: [GopherItem], from location: GopherLocation) -> String {
        var addresses: [String] = []
        var lines = items.map { item -> String in
            guard item.parsedItemType != .info, item.parsedItemType != .error else { return item.message }
            addresses.append(item.selector.hasPrefix("URL:")
                ? String(item.selector.dropFirst(4)) : item.location.gopherURL.absoluteString)
            return "[\(addresses.count)] \(item.message)"
        }
        lines += ["", "Source: \(location.gopherURL.absoluteString)"]
        if !addresses.isEmpty {
            lines += ["", "Links:"] + addresses.enumerated().map { "[\($0.offset + 1)] \($0.element)" }
        }
        return lines.joined(separator: "\n") + "\n"
    }

    static func fileName(_ title: String) -> String {
        let invalid = CharacterSet(charactersIn: "/\\?%*|:\"<>").union(.controlCharacters)
        let name = title.components(separatedBy: invalid).filter { !$0.isEmpty }.joined(separator: "-")
            .trimmingCharacters(in: CharacterSet(charactersIn: ".- "))
        return (name.isEmpty ? "page" : String(name.prefix(100))) + ".txt"
    }
}

#if !os(Linux)
import SwiftUI
import UniformTypeIdentifiers

struct TextFile: FileDocument {
    static let readableContentTypes = [UTType.plainText]
    var text: String

    init(text: String) { self.text = text }

    init(configuration: ReadConfiguration) throws {
        text = String(decoding: configuration.file.regularFileContents ?? Data(), as: UTF8.self)
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: Data(text.utf8))
    }
}
#endif
