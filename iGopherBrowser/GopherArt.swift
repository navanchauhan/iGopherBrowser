//
//  GopherArt.swift
//  iGopherBrowser
//

import Foundation
import GopherHelpers

/// Finds which lines of a page are drawings and how many columns the page needs.
/// Gopher pages are written for fixed-width screens, usually up to 80 columns.
struct GopherPageLayout: Equatable, Sendable {
    /// Text up to this wide is never wrapped. Longer lines are paragraphs unless drawn.
    nonisolated private static let screenColumns = 80
    /// Short pages do not grow past the size that fits this many columns.
    nonisolated private static let minimumColumns = 48

    private(set) var columns = Self.minimumColumns
    /// Columns needed by each drawn row. The rows of a drawing share its widest line.
    private(set) var drawn: [Int: Int] = [:]
    /// Drawings made of solid blocks, whose rows must touch.
    private(set) var solid: Set<Int> = []
    /// Columns needed by links that line up their titles with spaces.
    private(set) var linkColumns = 0

    nonisolated init() {}

    nonisolated init(_ items: [GopherItem]) {
        self.init(lines: items.map { $0.parsedItemType == .info ? $0.message : nil })
        linkColumns = items.filter { $0.parsedItemType != .info && Self.isAligned($0.message) }
            .map { GopherText.columns($0.message) }.max() ?? 0
    }

    /// `nil` marks a row that is not text.
    nonisolated init(lines: [String?]) {
        // Servers often pad lines with spaces, which need no room.
        let widths = lines.map { line in
            line.map { GopherText.columns(String($0.reversed().drop(while: \.isWhitespace).reversed())) } ?? 0
        }
        var start = 0
        while start < lines.count {
            guard Self.hasText(lines[start]) else {
                start += 1
                continue
            }
            var end = start
            while end < lines.count, Self.hasText(lines[end]) { end += 1 }
            let block = start..<end
            let drawnCount = block.filter { Self.looksDrawn(lines[$0]!) }.count
            if drawnCount * 2 >= block.count {
                let widest = block.map { widths[$0] }.max() ?? 0
                for row in block { drawn[row] = widest }
                if block.contains(where: { Self.hasBlocks(lines[$0]!) }) { solid.formUnion(block) }
            }
            start = end
        }
        columns = max(Self.minimumColumns, widths.filter { $0 <= Self.screenColumns }.max() ?? 0)
    }

    nonisolated static func isAligned(_ title: String) -> Bool {
        title.trimmingCharacters(in: .whitespaces).contains("  ")
    }

    nonisolated private static func hasText(_ line: String?) -> Bool {
        line?.contains { !$0.isWhitespace } ?? false
    }

    nonisolated private static func hasBlocks(_ line: String) -> Bool {
        line.unicodeScalars.contains { (0x2580...0x259F).contains($0.value) }
    }

    nonisolated private static func looksDrawn(_ line: String) -> Bool {
        let text = line.trimmingCharacters(in: .whitespaces)
        let symbols = text.filter { !$0.isLetter && !$0.isNumber && !$0.isWhitespace }.count
        if text.count >= 3, symbols * 2 >= text.count { return true }
        // Gaps inside a line hold a drawing or a table together.
        return text.count <= 132 && text.contains("   ")
    }
}

#if !os(Linux)
import CoreText
import SwiftUI

extension EnvironmentValues {
    /// The space on each side of a page. Links, text and the address field share it.
    var pageMargin: CGFloat {
        #if os(iOS)
        horizontalSizeClass == .regular ? 24 : 16
        #else
        16
        #endif
    }
}

/// Sizes the monospaced text of a page so that its columns fill the width of the screen.
struct TextGrid: Equatable {
    /// SF Mono measurements, in units of the font size.
    static let advance: CGFloat = 1266.0 / 2048
    private static let lineHeight: CGFloat = 1.178
    // A solid block is one em tall and sits above the middle of its line.
    private static let blockOffset: CGFloat = -0.1045

    #if os(macOS)
    private static let largestSize: CGFloat = 16
    private static let smallestProse: CGFloat = 10
    #else
    private static let largestSize: CGFloat = 20
    private static let smallestProse: CGFloat = 7
    #endif

    let width: CGFloat
    let scale: CGFloat
    /// Grows with the reader's text size setting. 1 is the default setting.
    let textScale: CGFloat

    init(width: CGFloat, scale: CGFloat, textScale: CGFloat) {
        // Lists report no width until they are laid out.
        self.width = width > 0 ? width : 320
        self.scale = max(scale, 1)
        self.textScale = textScale
    }

    /// The largest size at which `columns` characters fit. Characters are a whole number of
    /// pixels wide, so that neighbouring blocks and lines meet without a seam.
    func size(columns: Int) -> CGFloat {
        let fitting = width * scale / CGFloat(max(columns, 1))
        let largest = Self.largestSize * textScale * Self.advance * scale
        return max(1, min(fitting, largest).rounded(.down)) / scale / Self.advance
    }

    /// Paragraphs may wrap, so they never get smaller than the reader can see.
    func proseSize(columns: Int) -> CGFloat {
        max(size(columns: columns), Self.smallestProse * textScale)
    }

    /// Rows are whole pixels tall. Solid rows overlap by a pixel, so that a block which starts
    /// between two pixels still covers both edges of its row.
    func rowHeight(size: CGFloat, solid: Bool) -> CGFloat {
        let pixels = solid ? max(1, (size * scale - 1).rounded(.down)) : (size * Self.lineHeight * scale).rounded(.up)
        // Lists round up to the next pixel, which a rounding error would push a whole pixel too far.
        return (pixels - 0.05) / scale
    }

    func rowOffset(size: CGFloat, solid: Bool) -> CGFloat {
        // SwiftUI places the text up to half a pixel high. Keep both edges of the row covered.
        solid ? size * Self.blockOffset + 0.75 / scale : 0
    }

    /// Gives every character a whole number of columns. SF Mono lacks some symbols, and the
    /// fonts that replace it use other widths.
    @MainActor
    static func aligned(_ text: String, size: CGFloat) -> AttributedString {
        guard text.unicodeScalars.contains(where: { !isOnGrid($0) }) else { return AttributedString(text) }
        var result = AttributedString()
        var plain = ""
        for character in text {
            if character.unicodeScalars.allSatisfy(isOnGrid) {
                plain.append(character)
                continue
            }
            result += AttributedString(plain)
            plain = ""
            var symbol = AttributedString(String(character))
            symbol.kern = CGFloat(GopherText.cells(character)) * advance * size - width(of: character, size: size)
            result += symbol
        }
        return result + AttributedString(plain)
    }

    private nonisolated static func isOnGrid(_ scalar: Unicode.Scalar) -> Bool {
        scalar.value == 10 || (0x20...0x17F).contains(scalar.value) || (0x2500...0x259F).contains(scalar.value)
    }

    private struct Glyph: Hashable {
        let character: Character
        let size: CGFloat
    }

    @MainActor private static var widths: [Glyph: CGFloat] = [:]

    @MainActor
    private static func width(of character: Character, size: CGFloat) -> CGFloat {
        let glyph = Glyph(character: character, size: size)
        if let width = widths[glyph] { return width }
        #if os(macOS)
        let font = NSFont.monospacedSystemFont(ofSize: size, weight: .regular)
        #else
        let font = UIFont.monospacedSystemFont(ofSize: size, weight: .regular)
        #endif
        let line = CTLineCreateWithAttributedString(
            NSAttributedString(string: String(character), attributes: [.font: font]))
        let width = CGFloat(CTLineGetTypographicBounds(line, nil, nil, nil))
        if widths.count > 5000 { widths.removeAll() }
        widths[glyph] = width
        return width
    }
}
#endif
