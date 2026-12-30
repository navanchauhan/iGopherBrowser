//
//  GopherMenuParser.swift
//  iGopherBrowser
//

import Foundation
import GopherHelpers

enum GopherNetworkError: LocalizedError, Equatable {
    case invalidRequest
    case cannotConnect(String)
    case timedOut
    case interrupted
    case tooLarge(Int)
    case invalidMenu
    case server(String)

    nonisolated var errorDescription: String? {
        switch self {
        case .invalidRequest: "The server address, port, or selector is invalid."
        case .cannotConnect(let host): "Could not connect to \(host). Check the address and your network."
        case .timedOut: "The server took too long to respond. Try again."
        case .interrupted: "The connection was interrupted. Try again."
        case .tooLarge(let limit): "The response exceeds the \(limit / 1_048_576) MiB size limit."
        case .invalidMenu: "The server returned an incomplete or invalid Gopher directory."
        case .server(let message): "The server reported an error: \(message)"
        }
    }
}

/// Reads RFC 1436 menus. Real servers are looser than the RFC, so one bad line becomes plain
/// text instead of failing the page.
enum GopherMenuParser {
    nonisolated private static let maximumRows = 20_000

    nonisolated static func parse(_ data: Data) throws -> [GopherItem] {
        guard !data.contains(0) else { throw GopherNetworkError.invalidMenu }
        var lines = data.split(separator: 10, omittingEmptySubsequences: false)
        // The bytes after the final line ending are not a line.
        if lines.last?.isEmpty == true { lines.removeLast() }
        let isDOSArt = GopherText.isDOSArt(data)

        var items: [GopherItem] = []
        var foundRow = false
        var terminated = false
        var serverError: String?
        var primaryType = GopherItemType.directory
        for bytes in lines {
            try Task.checkCancellation()
            let line = GopherText.decode(bytes.last == 13 ? bytes.dropLast() : bytes, isDOSArt: isDOSArt)
            if line == "." {
                terminated = true
                break
            }
            guard items.count < maximumRows else { throw GopherNetworkError.invalidMenu }

            var item = GopherItem(rawLine: line)
            let fields = line.split(separator: "\t", omittingEmptySubsequences: false)
            let code = String(fields[0].prefix(1))
            item.message = GopherText.clean(String(fields[0].dropFirst()))
            switch code {
            case "i":
                foundRow = true
            case "3":
                foundRow = true
                item.parsedItemType = .error
                serverError = serverError ?? item.message
            default:
                if let target = destination(fields) {
                    foundRow = true
                    // A redundant server is another copy of the last primary item.
                    item.parsedItemType = code == "+" ? primaryType : itemType(code)
                    if code != "+" { primaryType = item.parsedItemType }
                    item.selector = String(fields[1])
                    item.host = target.host
                    item.port = target.port
                } else {
                    item.message = GopherText.clean(fields.count == 1 ? line : String(fields[0].dropFirst()))
                }
            }
            items.append(item)
        }
        guard foundRow || (terminated && items.isEmpty) else { throw GopherNetworkError.invalidMenu }
        if let serverError, items.allSatisfy({ $0.parsedItemType == .info || $0.parsedItemType == .error }) {
            throw GopherNetworkError.server(serverError)
        }
        return items
    }

    /// The library treats types it does not know as text. They are links, so offer a download.
    nonisolated static func itemType(_ code: String) -> GopherItemType {
        let type = getGopherFileType(item: code)
        return type == .info && code != "i" ? .binary : type
    }

    nonisolated static func isValidHost(_ host: String) -> Bool {
        !host.isEmpty && host.rangeOfCharacter(
            from: CharacterSet.whitespacesAndNewlines.union(.controlCharacters)
                .union(CharacterSet(charactersIn: "/@?#"))
        ) == nil
    }

    nonisolated private static func destination(_ fields: [Substring]) -> (host: String, port: Int)? {
        guard fields.count >= 2, !fields[0].isEmpty else { return nil }
        let host = fields.count > 2 ? fields[2].trimmingCharacters(in: .whitespaces) : ""
        let port = fields.count > 3 ? Int(fields[3].trimmingCharacters(in: .whitespaces)) : nil
        if let port, (1...65535).contains(port), isValidHost(host) { return (host, port) }
        // Web links carry their whole address in the selector.
        return fields[1].hasPrefix("URL:") ? (host, 70) : nil
    }
}

/// Turns server bytes into text that lines up in columns.
enum GopherText {
    // Bytes 0x80-0xFF of the DOS character set that ANSI and "block" art uses.
    nonisolated private static let dosCharacters = Array(
        "ÇüéâäàåçêëèïîìÄÅÉæÆôöòûùÿÖÜ¢£¥₧ƒáíóúñÑªº¿⌐¬½¼¡«»░▒▓│┤╡╢╖╕╣║╗╝╜╛┐"
            + "└┴┬├─┼╞╟╚╔╩╦╠═╬╧╨╤╥╙╘╒╓╫╪┘┌█▄▌▐▀αßΓπΣσµτΦΘΩδ∞φε∩≡±≥≤⌠⌡÷≈°∙·√ⁿ²■\u{A0}")

    /// RFC 1436 predates UTF-8, so older servers still send Latin-1 or DOS text.
    nonisolated static func decode(_ bytes: Data, isDOSArt: Bool) -> String {
        if let text = String(data: bytes, encoding: .utf8) { return text }
        if isDOSArt {
            return String(bytes.map { $0 < 128 ? Character(UnicodeScalar($0)) : dosCharacters[Int($0) - 128] })
        }
        return String(data: bytes, encoding: .windowsCP1252)
            ?? String(bytes.map { Character(UnicodeScalar($0)) })
    }

    /// Repeated ─ ═ █ ▄ ▀ ▒ ▓ bytes. In Latin-1 they would read ÄÄÄ ÍÍÍ ÛÛÛ, which nobody writes.
    nonisolated static func isDOSArt(_ data: Data) -> Bool {
        let drawing: Set<UInt8> = [0xb1, 0xb2, 0xc4, 0xcd, 0xdb, 0xdc, 0xdf]
        var previous: UInt8 = 0
        var run = 0
        for byte in data {
            run = byte == previous ? run + 1 : 1
            previous = byte
            if run == 3, drawing.contains(byte) { return String(data: data, encoding: .utf8) == nil }
        }
        return false
    }

    /// Applies tabs and backspaces, and drops colour codes and other control characters.
    nonisolated static func clean(_ line: String) -> String {
        guard line.unicodeScalars.contains(where: isControl) else { return line }
        var result: [Character] = []
        var column = 0
        var index = line.startIndex
        while index < line.endIndex {
            let character = line[index]
            index = line.index(after: index)
            switch character {
            case "\t":
                let spaces = 8 - column % 8
                result.append(contentsOf: repeatElement(" ", count: spaces))
                column += spaces
            case "\u{8}":
                if let last = result.popLast() { column -= cells(last) }
            case "\u{1B}":
                guard index < line.endIndex else { break }
                let isSequence = line[index] == "["
                index = line.index(after: index)
                while isSequence, index < line.endIndex {
                    let end = ("@"..."~").contains(line[index])
                    index = line.index(after: index)
                    if end { break }
                }
            case let character where character.unicodeScalars.allSatisfy(isControl):
                break
            default:
                result.append(character)
                column += cells(character)
            }
        }
        return String(result)
    }

    /// How many columns a terminal gives a line.
    nonisolated static func columns(_ line: String) -> Int {
        line.utf8.allSatisfy { $0 < 128 } ? line.utf8.count : line.reduce(0) { $0 + cells($1) }
    }

    nonisolated static func cells(_ character: Character) -> Int {
        guard let scalar = character.unicodeScalars.first, scalar.value >= 0x300 else { return 1 }
        switch scalar.value {
        case 0x300...0x36F, 0x200B...0x200F, 0xFE00...0xFE0F, 0xFEFF: return 0
        case 0x1100...0x115F, 0x2E80...0x303E, 0x3041...0xA4CF, 0xAC00...0xD7A3, 0xF900...0xFAFF,
             0xFE30...0xFE6F, 0xFF01...0xFF60, 0xFFE0...0xFFE6, 0x20000...0x3FFFD: return 2
        default:
            let showsEmoji = scalar.properties.isEmojiPresentation
                || character.unicodeScalars.contains { $0.value == 0xFE0F }
            return showsEmoji ? 2 : 1
        }
    }

    nonisolated private static func isControl(_ scalar: Unicode.Scalar) -> Bool {
        scalar.value < 32 || (127...159).contains(scalar.value)
    }
}
