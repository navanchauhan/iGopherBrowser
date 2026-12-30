import GopherHelpers
import SwiftUI
import Testing
@testable import iGopherBrowser

struct GopherArtTests {
    private let banner = [
        " ad88888ba               88     ad88",
        "d8\"     \"8b              \"\"    d8\"",
        "Y8,                             88",
    ]

    @Test("Every row of a drawing shares the width of its longest line")
    func findsBanner() {
        let layout = GopherPageLayout(lines: ["Welcome", ""] + banner + ["", "Pick a page", nil])
        #expect(layout.drawn == [2: 36, 3: 36, 4: 36])
        #expect(layout.solid.isEmpty)
        #expect(layout.columns == 48)
    }

    @Test("Paragraphs keep wrapping", arguments: [
        ["Welcome to my page.", "I write about computers, mostly."],
        [String(repeating: "A long paragraph sent as one line. ", count: 9)], ["", "   ", ""],
    ])
    func ignoresText(_ lines: [String]) {
        let layout = GopherPageLayout(lines: lines)
        #expect(layout.drawn.isEmpty)
        #expect(layout.columns == 48)
    }

    @Test("The page is as wide as its widest screen line, and wider drawings stand alone")
    func pageColumns() {
        let rule = String(repeating: "-", count: 72), wide = String(repeating: "█", count: 120)
        let layout = GopherPageLayout(lines: [rule, "", wide, "", String(repeating: "word ", count: 40)])
        #expect(layout.columns == 72)
        #expect(layout.drawn == [0: 72, 2: 120])
        #expect(layout.solid == [2])
    }

    #if !os(Linux)
    @Test("Text grows and shrinks so that its columns fill the screen", arguments: [
        (434.0, 80, 3.0), (434, 67, 3), (640, 80, 3), (358, 80, 3), (900, 80, 2), (640, 48, 3),
    ])
    func fillsWidth(width: CGFloat, columns: Int, scale: CGFloat) {
        let size = TextGrid(width: width, scale: scale, textScale: 1).size(columns: columns)
        let used = size * TextGrid.advance * CGFloat(columns)
        #expect(used <= width + 0.01)
        // Whole pixels leave less than one pixel unused per column, unless the size limit applies.
        #expect(used > width - CGFloat(columns) / scale || size > 15)
        let pixels = size * TextGrid.advance * scale
        #expect(abs(pixels - pixels.rounded()) < 0.001)
    }

    @Test("Larger text settings enlarge paragraphs but never overflow a drawing")
    func textSetting() {
        let grid = TextGrid(width: 434, scale: 3, textScale: 3)
        #expect(grid.proseSize(columns: 80) == 21)
        #expect(grid.size(columns: 80) * TextGrid.advance * 80 <= 434)
    }

    @Test("Every symbol takes a whole number of columns", arguments: [6.0, 9.7, 17.5])
    @MainActor
    func alignsSymbols(_ size: CGFloat) {
        func width(_ text: String) -> CGFloat {
            let view = Text(TextGrid.aligned(text, size: size)).font(.system(size: size, design: .monospaced)).fixedSize()
            let renderer = ImageRenderer(content: view)
            renderer.scale = 8
            return CGFloat(renderer.cgImage?.width ?? 0) / 8
        }
        let expected = size * TextGrid.advance * 24
        for symbol in ["█", "─", "é", "→", "■", "▲", "⣿", "★", "♥", "Ω", "Ж"] {
            #expect(abs(width("|" + String(repeating: symbol, count: 22) + "|") - expected) < 0.6, "\(symbol)")
        }
        for symbol in ["漢", "🙂"] {
            #expect(abs(width("|" + String(repeating: symbol, count: 11) + "|") - expected) < 0.6, "\(symbol)")
        }
    }
    #endif
}
