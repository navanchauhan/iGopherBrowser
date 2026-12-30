//
//  FileView.swift
//  iGopherBrowser
//
//  Created by Navan Chauhan on 12/16/23.
//
import Foundation
import GopherHelpers
import QuickLook
import SwiftUI
import TelemetryDeck
#if os(macOS) || os(Linux)
import AppKit
#endif

nonisolated func determineFileType(data: Data) -> String? {
    let signatures: [Data: String] = [
        Data([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]): "png",
        Data([0xFF, 0xD8, 0xFF]): "jpeg",
        Data("GIF87a".utf8): "gif",
        Data("GIF89a".utf8): "gif",
        Data("BM".utf8): "bmp",
        Data("%PDF-".utf8): "pdf",
        Data([0x50, 0x4B, 0x03, 0x04]): "docx",
        Data([0x50, 0x4B, 0x05, 0x06]): "docx",
        Data([0x50, 0x4B, 0x07, 0x08]): "docx",
        Data([0x49, 0x44, 0x33]): "mp3",
        Data([0x52, 0x49, 0x46, 0x46]): "wav",
        Data([0x00, 0x00, 0x00, 0x18, 0x66, 0x74, 0x79, 0x70]): "mp4",
        Data([0x6D, 0x6F, 0x6F, 0x76]): "mov",
        Data([0x1F, 0x8B]): "gz",
            // Add other file signatures as needed
    ]

    // Check for each signature
    for (signature, fileType) in signatures {
        if data.starts(with: signature) {
            return fileType
        }
    }

    return nil
}

extension FileView {
    init(_ file: OpenFile) {
        self.init(item: file.location.item(title: file.title), source: file.source)
    }
}

struct FileView: View {
    var item: GopherItem
    var source = PageSource.network
    private let loader = GopherFileLoader()
    @State private var savedCopyDate: Date?
    @State private var pageStore = PageStore.shared
    @State private var loadedFile: LoadedGopherFile?
    @State private var loadError: String?
    @State private var operationMessage: String?
    @State private var retryCount = 0
    @State private var showRaw = false
    @State private var isSaving = false
    #if os(Linux)
    @State private var previewImage: Image?
    #else
    @State private var previewURL: URL?
    @State private var textWidth: CGFloat = 0
    @Environment(\.displayScale) private var displayScale
    @Environment(\.pageMargin) private var margin
    @ScaledMetric(relativeTo: .caption) private var textScale: CGFloat = 1
    #endif
    @AppStorage("crtMode") var crtMode: Bool = false
    @AppStorage("crtPhosphorColor") var crtPhosphorColorRaw: String = CRTPhosphorColor.green.rawValue

    private var textColor: Color {
        crtMode ? (CRTPhosphorColor(rawValue: crtPhosphorColorRaw) ?? .green).color : .primary
    }

    private var loadID: String {
        "\(item.host):\(item.port)/\(item.selector)#\(item.parsedItemType)#\(retryCount)"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Image(systemName: "doc")
                Text(item.message.isEmpty ? "Download" : item.message)
                    .font(.headline)
                    .lineLimit(2)
                Spacer()
                if let file = loadedFile {
                    keepControl(file)
                    downloadControl(file)
                }
            }
            if let error = loadError {
                Text("Download failed").font(.headline)
                Text(error).textSelection(.enabled)
                Button("Retry") { retryCount += 1 }
                    .accessibilityIdentifier("retry-download-button")
            } else if let file = loadedFile {
                Text("\(file.fileURL.pathExtension.uppercased())  \u{2022}  \(ByteCountFormatter.string(fromByteCount: Int64(file.data.count), countStyle: .file))")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                if let savedCopyDate {
                    Text("Saved copy from \(savedCopyDate.formatted(date: .abbreviated, time: .shortened))")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                if let operationMessage {
                    Text(operationMessage).textSelection(.enabled)
                }
                if item.parsedItemType == .text {
                    if file.data.count > GopherFileLoader.textPreviewLimit {
                        Text("Showing the first 256 KB. Save the file to read the rest.")
                    }
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 0) {
                            ForEach(file.textChunks.indices, id: \.self) { index in
                                previewChunk(file.textChunks[index], columns: file.textColumns)
                            }
                        }
                    }
                    #if !os(Linux)
                    .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { textWidth = $0 }
                    #endif
                } else {
                    binaryPreview(file)
                }
            } else {
                ProgressView("Downloading file")
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        #if os(Linux)
        .padding()
        #else
        .padding(.vertical)
        .padding(.horizontal, margin)
        #endif
        .task(id: loadID) { await loadFile() }
        #if os(Linux)
        .onDisappear {
            previewImage = nil
            loadedFile = nil
        }
        #endif
    }

    #if os(Linux)
    private func previewChunk(_ chunk: GopherTextChunk, columns: Int) -> some View {
        previewText(chunk.text)
    }
    #else
    @ViewBuilder
    private func previewChunk(_ chunk: GopherTextChunk, columns: Int) -> some View {
        let grid = TextGrid(width: textWidth, scale: displayScale, textScale: textScale)
        let size = chunk.drawnColumns.map(grid.size) ?? grid.proseSize(columns: columns)
        let text = previewText(TextGrid.aligned(chunk.text, size: size), size: size)
            .fixedSize(horizontal: chunk.drawnColumns != nil, vertical: true)
        if chunk.isSolid, #available(iOS 26, macOS 26, visionOS 26, *) {
            text.lineHeight(.exact(points: grid.rowHeight(size: size, solid: true)))
        } else {
            text
        }
    }

    private func previewText(_ text: AttributedString, size: CGFloat) -> some View {
        styled(Text(text).font(.system(size: size, design: .monospaced)))
    }
    #endif

    private func previewText(_ text: String) -> some View {
        styled(Text(text).font(.system(.body, design: .monospaced)))
    }

    private func styled(_ text: Text) -> some View {
        text
            .foregroundStyle(textColor)
            .shadow(color: crtMode ? textColor.opacity(0.5) : .clear, radius: crtMode ? 2 : 0)
            .textSelection(.enabled)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private func binaryPreview(_ file: LoadedGopherFile) -> some View {
        if file.fileURL.pathExtension != "bin" || item.parsedItemType != .binary {
            #if os(Linux)
            if let previewImage {
                previewImage.resizable().scaledToFit()
                    .accessibilityLabel(item.message)
            }
            if file.fileURL.pathExtension != "bin" {
                Button("Open in Default App") { openPreview(file) }
                    .accessibilityIdentifier("preview-document-button")
            }
            #else
            Button("Preview Document") { previewURL = file.fileURL }
                .accessibilityIdentifier("preview-document-button")
                .quickLookPreview($previewURL)
            #endif
        }
        Button(showRaw ? "Hide Raw" : "Show Raw") { showRaw.toggle() }
            .accessibilityIdentifier("show-raw-button")
        if showRaw {
            if file.data.count > 4096 { Text("Showing the first 4 KB.") }
            ScrollView { previewText(file.rawPreview) }
        }
    }

    /// The server's file, or a stored copy when the server can't be reached.
    private func loadFromBestSource() async throws -> LoadedGopherFile {
        savedCopyDate = nil
        if source == .kept, let copy = pageStore.copy(of: item.location) {
            let file = try await loader.load(item, from: copy.data)
            savedCopyDate = copy.savedAt
            return file
        }
        do {
            let file = try await loader.load(item)
            pageStore.record(file.data, for: item.location, title: item.message)
            return file
        } catch let error as GopherNetworkError {
            guard let copy = pageStore.copy(of: item.location),
                  let file = try? await loader.load(item, from: copy.data) else { throw error }
            savedCopyDate = copy.savedAt
            return file
        }
    }

    private func keepControl(_ file: LoadedGopherFile) -> some View {
        let isKept = pageStore.isKept(item.location)
        return Button {
            if isKept {
                pageStore.removeKept(item.location)
            } else {
                do {
                    try pageStore.keep(file.data, for: item.location, title: item.message)
                } catch {
                    operationMessage = "Could not save the file. \(error.localizedDescription)"
                }
            }
        } label: {
            Label(isKept ? "Remove Offline Copy" : "Keep Offline",
                  systemImage: isKept ? "checkmark.circle.fill" : "arrow.down.circle")
        }
        .labelStyle(.iconOnly)
        .accessibilityIdentifier("keep-file-offline-button")
    }

    private func loadFile() async {
        loadedFile = nil
        loadError = nil
        operationMessage = nil
        showRaw = false
        #if os(Linux)
        previewImage = nil
        #else
        previewURL = nil
        #endif
        do {
            let file = try await loadFromBestSource()
            try Task.checkCancellation()
            loadedFile = file
            if file.fileURL.pathExtension == "bin" {
                TelemetryDeck.signal("applicationUnableToDetectFiletype",
                                     parameters: ["gopherURL": item.location.withoutSearchWords.displayString])
            }
            #if os(Linux)
            if ["png", "gif", "jpeg", "bmp"].contains(file.fileURL.pathExtension),
               file.data.count <= 8 * 1024 * 1024, let image = NSImage(data: file.data) {
                previewImage = Image(nsImage: image)
            }
            #endif
        } catch is CancellationError {
            return
        } catch {
            if !Task.isCancelled { loadError = error.localizedDescription }
        }
    }

    #if os(Linux)
    private func openPreview(_ file: LoadedGopherFile) {
        operationMessage = nil
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/xdg-open")
        process.arguments = [file.fileURL.path]
        process.terminationHandler = { process in
            Task { @MainActor in
                if loadedFile === file && process.terminationStatus != 0 {
                    operationMessage = "Could not open the preview. Save the file and choose an application."
                }
            }
        }
        do {
            try process.run()
        } catch {
            operationMessage = "Could not open the preview. \(error.localizedDescription)"
        }
    }
    #endif

    @ViewBuilder
    private func downloadControl(_ file: LoadedGopherFile) -> some View {
        #if os(macOS) || os(Linux)
        Button {
            saveFile(file)
        } label: {
            Label("Save As\u{2026}", systemImage: "square.and.arrow.down")
        }
        .disabled(isSaving)
        .accessibilityIdentifier("save-file-button")
        #else
        ShareLink(item: file.fileURL) {
            Label("Save As\u{2026}", systemImage: "square.and.arrow.up")
        }
        #endif
    }

    #if os(macOS) || os(Linux)
    private func saveFile(_ file: LoadedGopherFile) {
        let panel = NSSavePanel()
        panel.canCreateDirectories = true
        panel.isExtensionHidden = false
        panel.nameFieldStringValue = file.suggestedName
        guard panel.runModal() == .OK, let destination = panel.url else { return }
        isSaving = true
        operationMessage = "Saving file\u{2026}"
        Task {
            defer { isSaving = false }
            do {
                try await Task.detached(priority: .userInitiated) { try file.save(to: destination) }.value
                guard loadedFile === file else { return }
                operationMessage = "Saved to \(destination.path)"
                TelemetryDeck.signal("applicationSavedFile", parameters: ["file": destination.lastPathComponent])
            } catch {
                guard loadedFile === file else { return }
                operationMessage = "Could not save the file. \(error.localizedDescription)"
            }
        }
    }
    #endif
}
