//
//  GopherItemRow.swift
//  iGopherBrowser
//

import GopherHelpers
import SwiftUI

struct GopherItemRow: View {
    let item: GopherItem
    let linkColor: Color
    let textColor: Color
    let crtMode: Bool
    var index = 0
    var layout = GopherPageLayout()
    var availableWidth: CGFloat = 0
    let openDirectory: (GopherItem) -> Void
    let openSearch: (GopherItem) -> Void
    let openExternalURL: (URL) -> Void
    let openSession: (GopherItem) -> Void
    var openFile: (GopherItem) -> Void = { _ in }

    #if !os(Linux)
    @Environment(\.displayScale) private var displayScale
    @Environment(\.pageMargin) private var margin
    @ScaledMetric(relativeTo: .caption) private var textScale: CGFloat = 1
    @ScaledMetric(relativeTo: .body) private var bodySize: CGFloat = Self.defaultBodySize

    #if os(macOS)
    private static let defaultBodySize: CGFloat = 13
    #else
    private static let defaultBodySize: CGFloat = 17
    #endif

    private var grid: TextGrid {
        TextGrid(width: availableWidth - margin * 2, scale: displayScale, textScale: textScale)
    }

    // Links grow with the page, but stay easy to read and tap on a narrow screen.
    private var linkSize: CGFloat { max(bodySize, grid.proseSize(columns: layout.columns)) }
    #endif

    var body: some View {
        row
            #if !os(Linux)
            // The system's own row margins are zero beside the sidebar on iPhone Duo.
            .rowInsets(.horizontal, margin)
            #endif
    }

    @ViewBuilder
    private var row: some View {
        switch item.parsedItemType {
        case .info:
            infoText
                .foregroundStyle(textColor)
                .shadow(color: crtMode ? textColor.opacity(0.5) : .clear, radius: crtMode ? 2 : 0)
                .listRowSeparator(.hidden)
                #if !os(Linux)
                .rowInsets(.vertical, 0)
                #endif
                .accessibilityIdentifier("gopher-info-row")
        case .error:
            rowLabel(systemImage: "exclamationmark.triangle", title: item.message, color: textColor)
                .accessibilityIdentifier("gopher-error-row")
        case .directory:
            rowButton(systemImage: "folder") { openDirectory(item) }
                .accessibilityIdentifier("gopher-directory-row")
        case .search:
            rowButton(systemImage: "magnifyingglass") { openSearch(item) }
                .accessibilityIdentifier("gopher-search-row")
        case .text:
            fileLink(systemImage: "doc.plaintext")
                .accessibilityIdentifier("gopher-text-row")
        case .nameserver, .telnet, .tn3270Session:
            rowButton(systemImage: "terminal") { openSession(item) }
                .accessibilityIdentifier("gopher-session-row")
        default:
            if item.selector.hasPrefix("URL:"), let url = URL(string: String(item.selector.dropFirst(4))) {
                rowButton(systemImage: "link") { openExternalURL(url) }
                    .accessibilityIdentifier("gopher-external-link-row")
            } else {
                fileLink(systemImage: itemToImageType(item))
                    .accessibilityIdentifier("gopher-file-row")
            }
        }
    }

    @ViewBuilder
    private var infoText: some View {
        #if os(Linux)
        Text(item.message)
            .font(.system(.caption, design: .monospaced))
        #else
        if let columns = layout.drawn[index] {
            let size = grid.size(columns: max(columns, layout.columns))
            let solid = layout.solid.contains(index)
            Text(TextGrid.aligned(item.message, size: size))
                .font(.system(size: size, design: .monospaced))
                .fixedSize()
                .offset(y: grid.rowOffset(size: size, solid: solid))
                .frame(height: grid.rowHeight(size: size, solid: solid))
                .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            let size = grid.proseSize(columns: layout.columns)
            Text(TextGrid.aligned(item.message, size: size))
                .font(.system(size: size, design: .monospaced))
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, minHeight: grid.rowHeight(size: size, solid: false),
                       alignment: .leading)
        }
        #endif
    }

    private func fileLink(systemImage: String) -> some View {
        #if os(Linux)
        NavigationLink(destination: FileView(item: item)) {
            rowLabel(systemImage: systemImage, title: item.message, color: linkColor)
        }
        #else
        rowButton(systemImage: systemImage) { openFile(item) }
        #endif
    }

    private func rowButton(systemImage: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            rowLabel(systemImage: systemImage, title: item.message, color: linkColor)
        }
        .buttonStyle(.plain)
    }

    private func rowLabel(systemImage: String, title: String, color: Color) -> some View {
        HStack {
            Image(systemName: systemImage)
                #if !os(Linux)
                .frame(width: linkSize * 1.4)
                #endif
                .accessibilityHidden(true)
            #if os(Linux)
            Text(title)
            #else
            linkTitle(title)
            #endif
            Spacer(minLength: 0)
        }
        #if !os(Linux)
        .font(.system(size: linkSize))
        #endif
        .contentShape(Rectangle())
        .foregroundStyle(color)
        .shadow(color: crtMode ? color.opacity(0.5) : .clear, radius: crtMode ? 2 : 0)
        .accessibilityElement(children: .combine)
    }

    #if !os(Linux)
    @ViewBuilder
    private func linkTitle(_ title: String) -> some View {
        if GopherPageLayout.isAligned(title) {
            // The icon and its gap take about three characters.
            let room = TextGrid(width: grid.width - linkSize * 3, scale: displayScale, textScale: textScale)
            let size = min(linkSize, max(room.size(columns: layout.linkColumns), 11 * textScale))
            Text(TextGrid.aligned(title, size: size))
                .font(.system(size: size, design: .monospaced))
        } else {
            Text(title)
        }
    }
    #endif
}

#if !os(Linux)
private extension View {
    /// Row insets for some edges only. visionOS before 26 keeps the system's margins.
    @ViewBuilder
    func rowInsets(_ edges: Edge.Set, _ length: CGFloat) -> some View {
        #if os(visionOS)
        if #available(visionOS 26.0, *) { listRowInsets(edges, length) } else { self }
        #else
        listRowInsets(edges, length)
        #endif
    }
}
#endif
