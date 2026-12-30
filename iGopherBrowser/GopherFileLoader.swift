//
//  GopherFileLoader.swift
//  iGopherBrowser
//

import Foundation
import GopherHelpers

enum GopherFileError: LocalizedError, Equatable {
    case empty, binaryText, incomplete(String), server(String), directoryDestination, writeFailed

    nonisolated var errorDescription: String? {
        switch self {
        case .directoryDestination: return "Choose a file name instead of an existing folder."
        case .writeFailed: return "Check available disk space and write permissions, or choose another folder."
        case .empty: return "The server returned an empty response."
        case .binaryText: return "The server sent binary data instead of text."
        case .incomplete(let type): return "The \(type.uppercased()) file is incomplete or damaged."
        case .server(let reason): return "The server reported \(reason)"
        }
    }
}

/// Part of a text file that is shown at one size.
struct GopherTextChunk: Equatable, Sendable {
    /// The widest line of a drawing, which must not wrap. `nil` for paragraphs.
    var drawnColumns: Int?
    /// The rows of a block drawing must touch.
    var isSolid = false
    var text = ""
}

final class LoadedGopherFile: Sendable {
    #if os(Linux)
    nonisolated private static let previewRoot = FileManager.default.temporaryDirectory
        .appendingPathComponent("iGopherBrowser-" + UUID().uuidString, isDirectory: true)

    nonisolated static func removeActivePreviews() {
        try? FileManager.default.removeItem(at: previewRoot)
    }
    #endif

    let fileURL: URL
    let data: Data
    let textChunks: [GopherTextChunk]
    /// The number of columns that sets the text size of the file.
    let textColumns: Int
    let suggestedName: String

    nonisolated fileprivate init(data: Data, type: String, displayName: String,
                                 textChunks: [GopherTextChunk], textColumns: Int) throws {
        self.data = data
        self.textChunks = textChunks
        self.textColumns = textColumns
        let invalid = CharacterSet(charactersIn: "/\\?%*|:\"<>").union(.controlCharacters)
        let name = displayName.components(separatedBy: invalid).joined(separator: "-")
            .trimmingCharacters(in: .whitespacesAndNewlines.union(.init(charactersIn: ".")))
        let base = name.isEmpty ? "download" : String(name.prefix(120))
        suggestedName = base.lowercased().hasSuffix(".\(type)") ? base : "\(base).\(type)"

        #if os(Linux)
        try FileManager.default.createDirectory(at: Self.previewRoot, withIntermediateDirectories: true,
                                                attributes: [.posixPermissions: 0o700])
        let directory = Self.previewRoot.appendingPathComponent(UUID().uuidString)
        #else
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        #endif
        fileURL = directory.appendingPathComponent("preview.\(type)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false,
                                                attributes: [.posixPermissions: 0o700])
        do {
            try data.write(to: fileURL, options: .atomic)
        } catch {
            try? FileManager.default.removeItem(at: directory)
            throw error
        }
    }

    deinit {
        try? FileManager.default.removeItem(at: fileURL.deletingLastPathComponent())
    }

    nonisolated func save(to destination: URL) throws {
        var directory: ObjCBool = false
        if FileManager.default.fileExists(atPath: destination.path, isDirectory: &directory),
           directory.boolValue {
            throw GopherFileError.directoryDestination
        }
        do {
            try data.write(to: destination, options: .atomic)
        } catch {
            throw GopherFileError.writeFailed
        }
    }

    nonisolated var rawPreview: String {
        let bytes = data.prefix(4096)
        if !bytes.contains(0), let text = String(data: bytes, encoding: .utf8) {
            return text
        }
        return bytes.map { String(format: "%02X", $0) }.joined(separator: " ")
    }
}

struct GopherFileLoader {
    nonisolated static let textPreviewLimit = 256 * 1024

    func load(_ item: GopherItem) async throws -> LoadedGopherFile {
        let data = try await GopherNetwork.data(for: item.location, purpose: .file)
        try Task.checkCancellation()
        return try await load(item, from: data)
    }

    /// Prepares data that is already here, such as a copy kept on this device.
    func load(_ item: GopherItem, from data: Data) async throws -> LoadedGopherFile {
        let name = item.message
        let isText = item.parsedItemType == .text
        let file = try await Task.detached(priority: .userInitiated) {
            try Self.loadedFile(from: data, displayName: name, parsedTypeIsText: isText)
        }.value
        try Task.checkCancellation()
        return file
    }

    nonisolated static func loadedFile(
        from response: Data,
        displayName: String,
        parsedTypeIsText: Bool
    ) throws -> LoadedGopherFile {
        guard !response.isEmpty else { throw GopherFileError.empty }
        if response.first == Character("3").asciiValue,
           let line = String(data: response.prefix(1024).prefix(while: { $0 != 10 }), encoding: .utf8) {
            let fields = line.dropFirst().split(separator: "\t", omittingEmptySubsequences: false)
            if fields.count >= 4, Int(fields[3].trimmingCharacters(in: .whitespacesAndNewlines)) != nil {
                throw GopherFileError.server(String(fields[0].prefix(200)))
            }
        }
        var data = response
        var chunks: [GopherTextChunk] = []
        var columns = 0
        var type = parsedTypeIsText ? "txt" : determineFileType(data: data) ?? "bin"
        if parsedTypeIsText {
            guard !data.contains(0) else { throw GopherFileError.binaryText }
            // Some servers close the connection without dot framing. Only unescape framed text.
            if data == Data(".\r\n".utf8) || data.suffix(5) == Data("\r\n.\r\n".utf8) {
                data.removeLast(3)
                if data.starts(with: "..".utf8) { data.removeFirst() }
                let doubledDot = Data("\r\n..".utf8)
                if data.range(of: doubledDot) != nil {
                    var result = Data()
                    var start = data.startIndex
                    while let range = data.range(of: doubledDot, in: start..<data.endIndex) {
                        result.append(data[start..<(range.upperBound - 1)])
                        start = range.upperBound
                    }
                    result.append(data[start...])
                    data = result
                }
            }
            let lines = textLines(data)
            let layout = GopherPageLayout(lines: lines)
            chunks = textChunks(lines, layout: layout)
            columns = layout.columns
        } else {
            if type == "wav" {
                switch String(decoding: data.dropFirst(8).prefix(4), as: UTF8.self) {
                case "WEBP": type = "webp"
                case "AVI ": type = "avi"
                case "WAVE": break
                default: type = "bin"
                }
            }
            if type == "docx" && !displayName.lowercased().hasSuffix(".docx") { type = "zip" }
            try validate(data, type: type)
        }
        return try LoadedGopherFile(data: data, type: type, displayName: displayName,
                                    textChunks: chunks, textColumns: columns)
    }

    private nonisolated static func textLines(_ data: Data) -> [String] {
        var preview = data.prefix(textPreviewLimit)
        // Do not cut a line, and maybe a character, in half.
        if data.count > textPreviewLimit, let end = preview.lastIndex(of: 10) { preview = preview[...end] }
        if preview.starts(with: [0xef, 0xbb, 0xbf]) { preview = preview.dropFirst(3) }
        let isDOSArt = GopherText.isDOSArt(preview)
        let separator: UInt8 = preview.contains(10) ? 10 : 13
        let lines = preview.split(separator: separator, omittingEmptySubsequences: false).map { line in
            GopherText.decode(line.last == 13 ? line.dropLast() : line, isDOSArt: isDOSArt)
        }
        // Some links call a menu a text file. Show its words without the addresses.
        let isMenu = lines.contains { !$0.isEmpty } && lines.allSatisfy { line in
            line.isEmpty || line == "." || line.filter { $0 == "\t" }.count >= 3
        }
        return lines.map { line in
            GopherText.clean(isMenu ? String(line.prefix(while: { $0 != "\t" }).dropFirst()) : line)
        }
    }

    private nonisolated static func textChunks(_ lines: [String], layout: GopherPageLayout) -> [GopherTextChunk] {
        var chunks: [GopherTextChunk] = []
        var current = GopherTextChunk()
        var pending: [String] = []
        func finish() {
            guard !pending.isEmpty else { return }
            current.text = pending.joined(separator: "\n")
            chunks.append(current)
            pending = []
        }
        for (row, line) in lines.enumerated() {
            var next = GopherTextChunk()
            if let columns = layout.drawn[row] {
                next.drawnColumns = max(columns, layout.columns)
                next.isSolid = layout.solid.contains(row)
            } else if line.allSatisfy(\.isWhitespace) {
                next = current
            }
            if pending.count == 100 || next.drawnColumns != current.drawnColumns || next.isSolid != current.isSolid {
                finish()
                current = next
            }
            pending.append(line)
        }
        finish()
        return chunks
    }

    // Gopher has no content length. Check mandatory end markers for formats that provide one.
    private nonisolated static func validate(_ data: Data, type: String) throws {
        let complete: Bool
        switch type {
        case "png":
            // Files can carry extra bytes after the end marker, so look for it instead of
            // requiring it to be the very last thing in the response.
            complete = data.count >= 57 && data.dropFirst(12).prefix(4) == Data("IHDR".utf8)
                && data.range(of: Data([0, 0, 0, 0, 73, 69, 78, 68, 174, 66, 96, 130]), options: .backwards) != nil
        case "bmp", "wav", "webp", "avi":
            let offset = type == "bmp" ? 2 : 4
            let size = data.dropFirst(offset).prefix(4).reversed().reduce(0) { ($0 << 8) | Int($1) }
            complete = data.count >= (type == "bmp" ? 26 : 12) && data.count >= size + (type == "bmp" ? 0 : 8)
        case "gif":
            // Servers may add padding, a line ending, or a Gopher terminator.
            let padding: Set<UInt8> = [0, 10, 13, 26, 32, 46]
            complete = data.count >= 14 && data.last(where: { !padding.contains($0) }) == 0x3b
        case "jpeg": complete = jpegHasEndMarker(data)
        case "pdf": complete = data.suffix(1024).range(of: Data("%%EOF".utf8)) != nil
        case "zip", "docx":
            complete = data.count >= 22 && data.suffix(65557).range(of: Data([80, 75, 5, 6])) != nil
        default: return
        }
        guard complete else { throw GopherFileError.incomplete(type) }
    }

    // Skips the header segments first, because an embedded thumbnail has its own end marker.
    private nonisolated static func jpegHasEndMarker(_ data: Data) -> Bool {
        var index = data.startIndex + 2
        while index + 3 < data.endIndex, data[index] == 0xff {
            let marker = data[index + 1]
            if marker == 0xff {
                index += 1
                continue
            }
            let length = Int(data[index + 2]) << 8 | Int(data[index + 3])
            guard length >= 2, index + 2 + length <= data.endIndex else { return false }
            index += 2 + length
            if marker == 0xda {
                return data.range(of: Data([0xff, 0xd9]), in: index..<data.endIndex) != nil
            }
        }
        return false
    }
}
