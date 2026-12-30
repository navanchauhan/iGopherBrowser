//
//  GopherLocation.swift
//  iGopherBrowser
//

import Foundation
import GopherHelpers

struct GopherLocation: Hashable, Identifiable, Sendable {
    let host: String
    let port: Int
    /// Sent back to the server exactly as the menu gave it, as RFC 1436 requires.
    let selector: String
    /// The RFC 4266 item type. It says how to open the address and is never sent.
    let type: Character

    var id: String { displayString }

    var isRoot: Bool { selector.isEmpty || selector == "/" }

    /// The same for every address of a page, for finding its stored copy.
    var storageKey: String { "\(type)\t\(host.lowercased())\t\(port)\t\(isRoot ? "" : selector)" }

    /// A short name for tabs, history and saved pages.
    var title: String {
        if let tab = selector.firstIndex(of: "\t") {
            let words = selector[selector.index(after: tab)...]
            return self == Self.search(for: String(words)) ? "Search: \(words)" : "\(host): \(words)"
        }
        return isRoot ? host : "\(host)\(selector.hasPrefix("/") ? "" : "/")\(selector)"
    }

    /// What the server receives. A search on an empty selector sends only the words.
    var request: String { selector.hasPrefix("\t") ? String(selector.dropFirst()) : selector }

    /// The shortest address that opens this page again when typed.
    var displayString: String {
        if type == "1", isRoot { return "\(server)/" }
        let path = Self.escaped(selector)
        let candidates = ["\(server)\(path.hasPrefix("/") ? "" : "/")\(path)", "\(server)/\(type)\(path)"]
        return candidates.first { GopherLocation($0) == self } ?? "gopher://\(server)/\(type)\(path)"
    }

    /// The address without any search words, which nobody else should see.
    var withoutSearchWords: GopherLocation {
        GopherLocation(host: host, port: port, selector: String(selector.prefix { $0 != "\t" }), type: type)
    }

    /// The address in the RFC 4266 form other clients expect.
    var gopherURL: URL {
        let path = selector.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? ""
        return URL(string: isRoot ? "gopher://\(server)/" : "gopher://\(server)/\(type)\(path)")
            ?? URL(string: "gopher://gopher.navan.dev/")!
    }

    /// Reads what someone typed in the address field: an address, or words to look up in
    /// Veronica-2, the search engine for Gopher.
    static func typed(_ input: String) -> GopherLocation {
        let text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        return isSearch(text) ? search(for: text) : GopherLocation(text)
    }

    static func search(for words: String) -> GopherLocation {
        GopherLocation(host: "gopher.floodgap.com", selector: "/v2/vs\t\(words)", type: "7")
    }

    private static func isSearch(_ text: String) -> Bool {
        guard !text.isEmpty, !text.contains("://") else { return false }
        if text.prefix(while: { $0 != "/" }).contains(where: \.isWhitespace) { return true }
        // One word is a search unless something marks it as a server.
        return !text.contains { ".:/".contains($0) } && text.lowercased() != "localhost"
    }

    func shareURL(throughProxy: Bool) -> URL {
        guard throughProxy else { return gopherURL }
        // The proxy takes the same form as a gopher URL, item type included.
        return URL(string: gopherURL.absoluteString.replacingOccurrences(
            of: "gopher://", with: "https://gopher.navan.dev/", options: .anchored)) ?? gopherURL
    }

    private var server: String { host.contains(":") ? "[\(host)]:\(port)" : "\(host):\(port)" }

    init(host: String, port: Int = 70, selector: String = "", type: Character = "1") {
        self.host = host.isEmpty ? "gopher.navan.dev" : host
        self.port = port
        self.selector = selector
        self.type = type
    }

    /// Reads a gopher URL, or an address typed without the scheme.
    init(_ input: String, defaultPort: Int = 70, defaultHost: String = "gopher.navan.dev") {
        var rest = input.trimmingCharacters(in: .whitespacesAndNewlines)[...]
        var isURL = false
        if let separator = rest.range(of: "://"), rest[..<separator.lowerBound].allSatisfy(\.isLetter) {
            isURL = true
            rest = rest[separator.upperBound...]
        }
        let slash = rest.firstIndex(of: "/") ?? rest.endIndex
        let server = rest[..<slash]
        let target = Self.target(String(rest[slash...].dropFirst()), isURL: isURL)

        var host = server
        var port: Substring?
        if server.hasPrefix("["), let end = server.firstIndex(of: "]") {
            host = server[server.index(after: server.startIndex)..<end]
            port = server[end...].dropFirst(2)
        } else if let colon = server.firstIndex(of: ":"), colon == server.lastIndex(of: ":") {
            host = server[..<colon]
            port = server[server.index(after: colon)...]
        }
        let number = port.flatMap { Int($0) }.flatMap { (1...65535).contains($0) ? $0 : nil }
        self.init(host: host.isEmpty ? defaultHost : String(host), port: number ?? defaultPort,
                  selector: target.selector, type: target.type)
    }

    /// RFC 4266 puts the item type before the selector: /0/about.txt. People also type
    /// addresses without one, so a path that does not start with a type opens as a menu.
    private static func target(_ path: String, isURL: Bool) -> (type: Character, selector: String) {
        guard let type = path.first else { return ("1", "") }
        let rest = path.dropFirst()
        let standsAlone = rest.isEmpty || rest.hasPrefix("/") || rest.hasPrefix("%09")
        let hasType = switch type {
        case "0"..."9": isURL || !(rest.first?.isNumber ?? false)
        case "h": standsAlone || rest.hasPrefix("URL:")
        case "g", "I": standsAlone || (isURL && isImageName(rest))
        case "T", "s", "d", ";", "<", ":", "p", "P": standsAlone
        default: false
        }
        if hasType { return (type, unescaped(String(rest))) }
        let selector = "/" + unescaped(path)
        // Many servers put their search at /search.
        return (selector.contains("\t") || selector == "/search" ? "7" : "1", selector)
    }

    private static func isImageName(_ path: Substring) -> Bool {
        ["gif", "png", "jpg", "jpeg", "bmp", "webp"].contains { path.lowercased().hasSuffix(".\($0)") }
    }

    private static func unescaped(_ text: String) -> String { text.removingPercentEncoding ?? text }

    private static func escaped(_ text: String) -> String {
        text.addingPercentEncoding(
            withAllowedCharacters: CharacterSet.whitespacesAndNewlines.union(.controlCharacters)
                .union(CharacterSet(charactersIn: "%")).inverted) ?? text
    }
}

extension GopherItem {
    nonisolated var location: GopherLocation {
        GopherLocation(host: host, port: port, selector: selector,
                       type: fileTypeToGopherItem(fileType: parsedItemType).first ?? "1")
    }
}

extension GopherLocation {
    func item(title: String? = nil) -> GopherItem {
        var item = GopherItem(rawLine: "")
        item.parsedItemType = GopherMenuParser.itemType(String(type))
        item.message = title ?? selector.split(separator: "/").last.map(String.init) ?? host
        item.host = host
        item.port = port
        item.selector = selector
        return item
    }
}
