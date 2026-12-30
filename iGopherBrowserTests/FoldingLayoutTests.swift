#if os(iOS)
import GopherHelpers
import SwiftData
import SwiftUI
import Testing
import UIKit
@testable import iGopherBrowser

/// Renders the browser at the sizes iPhone Duo uses. The test report keeps the pictures, and
/// LAYOUT_IMAGES can name a folder to save them in. BrowserEndToEndTests covers keeping your place when the size class changes.
@MainActor
@Suite(.serialized)
struct FoldingLayoutTests {
    @Test("The browser fills both displays", arguments: [
        ("closed-portrait", 466.0, 678.0, UIUserInterfaceSizeClass.compact),
        ("closed-landscape", 678.0, 466.0, .compact),
        ("open-portrait", 669.0, 951.0, .regular),
        ("open-landscape", 951.0, 669.0, .regular),
        ("half-split", 475.0, 669.0, .compact),
    ])
    func fillsDisplay(_ layout: (String, Double, Double, UIUserInterfaceSizeClass)) async throws {
        let screen = try await FoldingScreen()
        defer { screen.close() }
        try await screen.show(width: layout.1, height: layout.2, sizeClass: layout.3, name: layout.0)
        let field = try #require(screen.addressField)
        let frame = field.convert(field.bounds, to: screen.window)
        #expect(screen.window.bounds.contains(frame))
        // The page keeps most of the width, unless a sidebar sits beside it. A folded iPhone
        // Duo simulator puts its side buttons inside the larger windows.
        let pageWidth = layout.1 >= 700 && layout.3 == .regular ? layout.1 - 340 : layout.1
        #expect(frame.width > min(pageWidth, 720) * 0.35)
    }

    @Test("The sidebar never covers the page when the display opens in portrait")
    func opensUncovered() async throws {
        let screen = try await FoldingScreen(page: Array(repeating: String(repeating: "█", count: 80), count: 12))
        defer { screen.close() }
        for turn in 0..<4 {
            try await screen.show(width: 669, height: 951, sizeClass: .regular, name: "unfolded-\(turn)")
            try expectUncovered(screen, "turn \(turn)")
            try await screen.show(width: 466, height: 678, sizeClass: .compact, name: "folded")
        }
        try await screen.show(width: 951, height: 669, sizeClass: .regular, name: "opened-landscape")
        try await screen.show(width: 669, height: 951, sizeClass: .regular, name: "turned")
        try expectUncovered(screen, "turned")
    }

    private func expectUncovered(_ screen: FoldingScreen, _ step: Comment) throws {
        let field = try #require(screen.addressField)
        #expect(field.convert(field.bounds, to: screen.window).minX < 60, step)
        let (ink, scale) = screen.inkRows()
        #expect(CGFloat(ink.max() ?? 0) >= (try artWidth(screen, scale)), step)
    }

    /// How many pixels 80 columns take on the page, less one for rounding.
    private func artWidth(_ screen: FoldingScreen, _ scale: CGFloat) throws -> CGFloat {
        let size = TextGrid(width: try #require(screen.textWidth), scale: scale, textScale: 1).size(columns: 80)
        return (size * 1266 / 2048 * scale).rounded() * 80 - 1
    }

    /// A block of █ must come out as one solid rectangle, 80 columns wide and 12 rows tall.
    @Test("Solid art has no gaps", arguments: [375.0, 390, 402, 440, 466, 669, 834, 951])
    func drawsSolidBlocks(_ width: Double) async throws {
        let screen = try await FoldingScreen(page: Array(repeating: String(repeating: "█", count: 80), count: 12))
        defer { screen.close() }
        try await screen.show(width: width, height: 800, sizeClass: .compact, name: "solid-\(Int(width))")
        let (ink, scale) = screen.inkRows()
        let art = try artWidth(screen, scale)
        let filled = ink.indices.filter { CGFloat(ink[$0]) >= art }
        let first = try #require(filled.first), last = try #require(filled.last)
        // Every pixel row from the first to the last is filled from edge to edge.
        #expect(filled.count == last - first + 1)
        // The character width gives the font size, and that gives the row height.
        let size = CGFloat(ink.max() ?? 0) / 80 / scale * 2048 / 1266
        let grid = TextGrid(width: width, scale: scale, textScale: 1)
        let height = (grid.rowHeight(size: size, solid: true) * scale).rounded()
        #expect(abs(filled.count - Int(height) * 12) <= 2)
    }

    @Test("A page beside the sidebar uses the width it has")
    func fillsWidthBesideSidebar() async throws {
        let screen = try await FoldingScreen(page: Array(repeating: String(repeating: "█", count: 80), count: 4))
        defer { screen.close() }
        try await screen.show(width: 951, height: 669, sizeClass: .regular, name: "sidebar")
        let (ink, scale) = screen.inkRows()
        #expect(CGFloat(ink.max() ?? 0) >= (try artWidth(screen, scale)))
    }

    @Test("Links keep the page margin", arguments: [
        ("compact", 466.0, 678.0, UIUserInterfaceSizeClass.compact, 16.0),
        ("regular", 669.0, 951.0, .regular, 24.0),
        ("beside-sidebar", 951.0, 669.0, .regular, 24.0),
    ])
    func linksKeepMargin(_ layout: (String, Double, Double, UIUserInterfaceSizeClass, Double)) async throws {
        let screen = try await FoldingScreen(page: Array(repeating: "Link", count: 6), type: .directory)
        defer { screen.close() }
        try await screen.show(width: layout.1, height: layout.2, sizeClass: layout.3, name: "links-\(layout.0)")
        let field = try #require(screen.addressField)
        // The field's text starts 12 points inside its box, and the box sits on the margin.
        let start = field.convert(field.bounds, to: screen.window).minX - 12
        let margin = CGRect(x: start - layout.4 + 2, y: 110, width: layout.4 - 3, height: 150)
        let links = CGRect(x: start, y: 110, width: 60, height: 150)
        #expect(screen.pixels(in: links).contains { $0.min()! < 128 })
        #expect(!screen.pixels(in: margin).contains { $0.min()! < 200 })
    }

    @Test("CRT mode colours every accent", arguments: CRTPhosphorColor.allCases)
    func accentFollowsPhosphor(_ phosphor: CRTPhosphorColor) async throws {
        func blue(_ screen: FoldingScreen) -> Int {
            screen.pixels(in: screen.window.bounds).count { Int($0[2]) > Int(max($0[0], $0[1])) + 60 }
        }
        let screen = try await FoldingScreen()
        defer {
            UserDefaults.standard.set(false, forKey: "crtMode")
            screen.close()
        }
        try await screen.show(width: 951, height: 669, sizeClass: .regular, name: "accent-blue")
        #expect(blue(screen) > 500)
        UserDefaults.standard.set(phosphor.rawValue, forKey: "crtPhosphorColor")
        UserDefaults.standard.set(true, forKey: "crtMode")
        try await screen.show(width: 951, height: 669, sizeClass: .regular, name: "accent-\(phosphor.rawValue)")
        #expect(blue(screen) == 0)
    }
}

@MainActor
private final class FoldingScreen {
    let window: UIWindow
    let controller: UIHostingController<AnyView>

    init(page: [String]? = nil, type: GopherItemType = .info) async throws {
        // A fresh install would cover the page with a tip and the What's New sheet.
        UserDefaults.standard.set(true, forKey: "hasFinishedFirstRunTips")
        UserDefaults.standard.set(WhatsNewConfig.currentVersion, forKey: "lastSeenWhatsNewVersion")
        UserDefaults.standard.set(false, forKey: "crtMode")
        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let container = try ModelContainer(
            for: Bookmark.self, HistoryItem.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        container.mainContext.insert(Bookmark(title: "Floodgap", host: "gopher.floodgap.com", port: 70, selector: "/"))
        let session = BrowserSession()
        session.urlText = "gopher.navan.dev:70/"
        session.currentLocation = GopherLocation(host: "gopher.navan.dev", selector: "/")
        session.items = page.map { $0.map { Self.item(type, $0) } } ?? Self.page
        controller = UIHostingController(
            rootView: AnyView(ContentView(browserSession: session).modelContainer(container)))
        window = UIWindow(windowScene: scene)
        window.rootViewController = controller
        window.makeKeyAndVisible()
    }

    func close() { window.isHidden = true }

    func show(width: Double, height: Double, sizeClass: UIUserInterfaceSizeClass, name: String) async throws {
        controller.traitOverrides.horizontalSizeClass = sizeClass
        controller.traitOverrides.verticalSizeClass = .regular
        window.frame = CGRect(x: 0, y: 0, width: width, height: height)
        window.layoutIfNeeded()
        try await Task.sleep(for: .milliseconds(900))
        let picture = try #require(picture().pngData())
        Attachment.record(picture, named: "\(name).png")
        guard let folder = ProcessInfo.processInfo.environment["LAYOUT_IMAGES"] else { return }
        try picture.write(to: URL(fileURLWithPath: folder).appendingPathComponent("\(name).png"))
    }

    private func picture() -> UIImage {
        UIGraphicsImageRenderer(bounds: window.bounds).image { _ in
            window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
        }
    }

    /// For each pixel row, the longest unbroken run of fully drawn pixels.
    func inkRows() -> ([Int], CGFloat) {
        window.overrideUserInterfaceStyle = .light
        window.layoutIfNeeded()
        let image = picture().cgImage!
        var pixels = [UInt8](repeating: 255, count: image.width * image.height)
        CGContext(data: &pixels, width: image.width, height: image.height, bitsPerComponent: 8,
                  bytesPerRow: image.width, space: CGColorSpaceCreateDeviceGray(),
                  bitmapInfo: CGImageAlphaInfo.none.rawValue)!
            .draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        let rows = (0..<image.height).map { y in
            var run = 0, longest = 0
            for pixel in pixels[(y * image.width)..<((y + 1) * image.width)] {
                run = pixel < 8 ? run + 1 : 0
                longest = max(longest, run)
            }
            return longest
        }
        return (rows, CGFloat(image.width) / window.bounds.width)
    }

    /// The red, green and blue values of every pixel in an area of the window.
    func pixels(in area: CGRect) -> [[UInt8]] {
        let image = picture().cgImage!
        let scale = CGFloat(image.width) / window.bounds.width
        let part = image.cropping(to: area.applying(.init(scaleX: scale, y: scale)).integral)!
        var data = [UInt8](repeating: 0, count: part.width * part.height * 4)
        CGContext(data: &data, width: part.width, height: part.height, bitsPerComponent: 8,
                  bytesPerRow: part.width * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                  bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
            .draw(part, in: CGRect(x: 0, y: 0, width: part.width, height: part.height))
        return stride(from: 0, to: data.count, by: 4).map { Array(data[$0..<($0 + 3)]) }
    }

    /// The width between the page margins, which the address field and its button fill on
    /// pages up to 720 points wide.
    var textWidth: CGFloat? { addressField.map { $0.bounds.width + 24 + 8 + 44 } }

    var addressField: UITextField? {
        func search(_ view: UIView) -> UITextField? {
            if let field = view as? UITextField { return field }
            return view.subviews.lazy.compactMap(search).first
        }
        return search(window)
    }

    /// The home page of gopher.navan.dev, which is 74 columns wide.
    private static let page: [GopherItem] = {
        let rows = [
            #"i                                                   "#,
            #"i ad88888ba                     88    ad88          "#,
            #"i d8"     "8b                    ""   d8"     ,d     "#,
            #"i Y8,                                 88      88     "#,
            #"i `Y8aaaaa,   8b      db      d8 88 MM88MMM MM88MMM  "#,
            #"i   `"""""8b, `8b    d88b    d8' 88   88      88     "#,
            #"i         `8b  `8b  d8'`8b  d8'  88   88      88     "#,
            #"i Y8a     a8P   `8bd8'  `8bd8'   88   88      88,    "#,
            #"i  "Y88888P"      YP      YP     88   88      "Y888  "#,
            #"i                                                    "#,
            #"i                                                    "#,
            #"i                                                                          "#,
            #"i   ,ad8888ba,                          88                                 "#,
            #"i  d8"'    `"8b                         88                                 "#,
            #"i d8'                                   88                                 "#,
            #"i 88             ,adPPYba,  8b,dPPYba,  88,dPPYba,   ,adPPYba, 8b,dPPYba,  "#,
            #"i 88      88888 a8"     "8a 88P'    "8a 88P'    "8a a8P_____88 88P'   "Y8  "#,
            #"i Y8,        88 8b       d8 88       d8 88       88 8PP""""""" 88          "#,
            #"i  Y8a.    .a88 "8a,   ,a8" 88b,   ,a8" 88       88 "8b,   ,aa 88          "#,
            #"i   `"Y88888P"   `"YbbdP"'  88`YbbdP"'  88       88  `"Ybbd8"' 88          "#,
            #"i                           88                                             "#,
            #"i                           88                                             "#,
            #"i Welcome to my Gopherspace!"#,
            #"i My website with HTML/CSS is at https://web.navan.dev"#,
            #"hweb.navan.dev\#tURL:https://web.navan.dev/?utm_source=gopher\#tgopher.navan.dev\#t70"#,
            #"i        ( •_•)O*¯`·.¸.·´¯`°Q(•_• )"#,
            #"1My Posts\#t/posts\#tgopher.navan.dev\#t70"#,
            #"1About Me\#t/about\#tgopher.navan.dev\#t70"#,
            #"0About Swift-Gopher\#t/about_swift_gopher.md\#tgopher.navan.dev\#t70"#,
            #"1iGopherBrowser - a modern gopher client\#t/igopherbrowser\#tgopher.navan.dev\#t70"#,
            #"iOther interesting Gopherspaces:"#,
            #"1All the gopher servers in the world (via Floodgap)\#t/world\#tgopher.floodgap.com\#t70"#,
            #"1Read-only mirror of Hacker News\#t/\#thngopher.com\#t70"#,
            #"1Read-only mirror of Reddit\#t/\#tgopherddit.com\#t70"#,
            #"1SDF User Gopherspace (lots of blogs/diaries)\#t/maps\#tsdf.org\#t70"#,
            #"i                 \(^-^)/"#,
            #"i"#,
            #"7Search Server\#t/search\#tgopher.navan.dev\#t70"#,
            #"i------------------------------------------------------------------------"#,
            #"i                              generated and served by swift-gopher/3.1.0"#,
        ]
        return try! GopherMenuParser.parse(Data(rows.joined(separator: "\r\n").utf8))
    }()

    private static func item(_ type: GopherItemType, _ message: String) -> GopherItem {
        var item = GopherItem(rawLine: "i\(message)\t/\tlocalhost\t70")
        item.message = message
        item.parsedItemType = type
        return item
    }
}
#endif
