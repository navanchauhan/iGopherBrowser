import Foundation
import Testing
@testable import iGopherBrowser

struct GopherFileLoaderTests {
    @Test("Detects known file signatures")
    func detectsKnownFileSignatures() {
        #expect(determineFileType(data: Data([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A])) == "png")
        #expect(determineFileType(data: Data([0xFF, 0xD8, 0xFF])) == "jpeg")
        #expect(determineFileType(data: Data("%PDF-".utf8)) == "pdf")
        #expect(determineFileType(data: Data([0x00, 0x01, 0x02])) == nil)
    }

    @Test("Gopher CRLF line endings do not introduce blank lines")
    func normalizesText() throws {
        let file = try GopherFileLoader.loadedFile(
            from: Data("first\r\nsecond".utf8), displayName: "about.txt", parsedTypeIsText: true)
        #expect(file.textChunks.map(\.text) == ["first\nsecond"])
    }

    @Test("Chunks text files and writes a temp file")
    func chunksTextFiles() throws {
        let data = (0..<205).map { "line-\($0)" }.joined(separator: "\n").data(using: .utf8)!
        let loaded = try GopherFileLoader.loadedFile(
            from: data,
            displayName: "about.txt",
            parsedTypeIsText: true
        )

        #expect(loaded.textChunks.count == 3)
        #expect(loaded.fileURL.pathExtension == "txt")
        #expect(FileManager.default.fileExists(atPath: loaded.fileURL.path))
    }

    @Test("Framed Gopher text strips the terminator and removes dot escaping")
    func framedText() throws {
        let file = try GopherFileLoader.loadedFile(
            from: Data("..first\r\n..second\r\n.\r\n".utf8), displayName: "guide.txt", parsedTypeIsText: true)
        #expect(file.data == Data(".first\r\n.second\r\n".utf8))
        #expect(file.textChunks.map(\.text) == [".first\n.second\n"])
    }

    @Test("Empty responses, Gopher errors and binary text do not produce previews")
    func rejectsMalformedResponses() {
        for (response, expected) in [
            (Data(), GopherFileError.empty),
            (Data("3File missing\tfake\tlocalhost\t70\r\n.\r\n".utf8), .server("File missing")),
            (Data([65, 0, 66]), .binaryText)
        ] {
            #expect(throws: expected) {
                try GopherFileLoader.loadedFile(from: response, displayName: "test", parsedTypeIsText: true)
            }
        }
    }

    @Test("A complete PNG keeps its original bytes and extension")
    func validImage() throws {
        let png = try #require(Data(base64Encoded:
            "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII="))
        let file = try GopherFileLoader.loadedFile(from: png, displayName: "pixel.png", parsedTypeIsText: false)
        #expect(file.suggestedName == "pixel.png")
        #expect(file.fileURL.pathExtension == "png")
        #expect(try Data(contentsOf: file.fileURL) == png)
    }

    @Test("Extra bytes after a complete image do not make it look damaged",
          arguments: [[], [0], [13, 10], [13, 10, 46, 13, 10]] as [[UInt8]])
    func acceptsTrailingBytes(_ trailing: [UInt8]) throws {
        let png = try #require(Data(base64Encoded:
            "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII="))
        let gif = try #require(Data(base64Encoded: "R0lGODlhAQABAIAAAAAAAP///yH5BAEAAAAALAAAAAABAAEAAAIBRAA7"))
        let jpeg = Data([0xff, 0xd8, 0xff, 0xe0, 0, 4, 1, 2, 0xff, 0xda, 0, 2, 1, 2, 3, 0xff, 0xd9])
        let images: [(String, Data)] = [("png", png), ("gif", gif), ("jpeg", jpeg)]
        for (type, image) in images {
            let response = image + Data(trailing)
            let file = try GopherFileLoader.loadedFile(from: response, displayName: "image", parsedTypeIsText: false)
            #expect(file.fileURL.pathExtension == type)
            #expect(file.data == response)
        }
    }

    @Test("Interrupted images and documents cannot be saved as complete downloads")
    func rejectsPartialFiles() {
        let wav = Data("RIFF".utf8) + Data([100, 0, 0, 0]) + Data("WAVE".utf8)
        let partialFiles: [(String, Data)] = [
            ("png", Data([137, 80, 78, 71, 13, 10, 26, 10])),
            ("jpeg", Data([0xff, 0xd8, 0xff, 0x01])),
            ("gif", Data("GIF89a".utf8)),
            ("bmp", Data([66, 77, 100, 0, 0, 0])),
            ("wav", wav),
            ("pdf", Data("%PDF-1.4\nincomplete object".utf8)),
            ("zip", Data([80, 75, 3, 4])),
            // The only end marker belongs to a thumbnail inside the header segment.
            ("jpeg", Data([0xff, 0xd8, 0xff, 0xe1, 0, 6, 0xff, 0xd8, 0xff, 0xd9, 0xff, 0xda, 0, 2, 1, 2]))
        ]
        for (type, response) in partialFiles {
            #expect(throws: GopherFileError.incomplete(type)) {
                try GopherFileLoader.loadedFile(from: response, displayName: type, parsedTypeIsText: false)
            }
        }
    }

    @Test("Preview limits leave saved bytes intact and the temporary preview is removed on release")
    func saveAndCleanup() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false)
        defer { try? FileManager.default.removeItem(at: directory) }
        let destination = directory.appendingPathComponent("saved.txt")
        let bytes = Data(repeating: 65, count: GopherFileLoader.textPreviewLimit + 16)
        let preview: URL
        do {
            let file = try GopherFileLoader.loadedFile(from: bytes, displayName: "../readme", parsedTypeIsText: true)
            preview = file.fileURL
            #expect(!file.suggestedName.contains("/"))
            #expect(file.textChunks.first?.text.utf8.count == GopherFileLoader.textPreviewLimit)
            #expect(file.rawPreview.count == 4096)
            #expect(throws: GopherFileError.directoryDestination) { try file.save(to: directory) }
            #expect(throws: GopherFileError.writeFailed) {
                try file.save(to: directory.appendingPathComponent("missing/child.txt"))
            }
            try file.save(to: destination)
        }
        #expect(!FileManager.default.fileExists(atPath: preview.deletingLastPathComponent().path))
        #expect(try Data(contentsOf: destination) == bytes)
    }
}
