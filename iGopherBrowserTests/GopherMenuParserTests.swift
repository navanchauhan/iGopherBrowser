import Foundation
import GopherHelpers
import Testing
@testable import iGopherBrowser

struct GopherMenuParserTests {
    private func parse(_ menu: String) throws -> [GopherItem] {
        try GopherMenuParser.parse(Data(menu.utf8))
    }

    @Test("Reads rows with and without the closing period", arguments: ["", ".\r\n", ".", ".\r\n1After\t/\thost\t70\r\n"])
    func closingPeriod(_ ending: String) throws {
        let items = try parse("i\t\terror.host\t1\r\n1Docs\t/docs\texample.org\t70   \r\n" + ending)
        #expect(items.map(\.message) == ["", "Docs"])
        #expect(items.last?.selector == "/docs")
        #expect(items.last?.host == "example.org")
        #expect(items.last?.port == 70)
    }

    @Test("Selectors are kept exactly as sent", arguments: ["", "/", "about", "/a%20b", " 1/x ", "URL:http://a.b/%41"])
    func exactSelectors(_ selector: String) throws {
        #expect(try parse("1Docs\t\(selector)\texample.org\t70\r\n").first?.selector == selector)
    }

    @Test("Extra fields and a missing final line ending are fine")
    func looseRows() throws {
        let items = try parse("1Plus\t/plus\texample.org\t70\t+\n0Last\t/last\texample.org\t70")
        #expect(items.map(\.selector) == ["/plus", "/last"])
    }

    @Test("A redundant server takes the type of the item it copies")
    func redundantServer() throws {
        let items = try parse("0File\t/f\ta.org\t70\r\n+Mirror\t/f\tb.org\t70\r\n+Mirror 2\t/f\tc.org\t70\r\n")
        #expect(items.map(\.parsedItemType) == [.text, .text, .text])
        #expect(items.last?.host == "c.org")
    }

    @Test("Broken rows become text, and unknown types can be downloaded")
    func mixedRows() throws {
        let items = try parse("Plain words\r\n1No port\t/x\texample.org\r\nxOther\t/x\texample.org\t70\r\n3Gone\t\terror.host\t1\r\n")
        #expect(items.map(\.message) == ["Plain words", "No port", "Other", "Gone"])
        #expect(items.map(\.parsedItemType) == [.info, .info, .binary, .error])
    }

    @Test("Responses without a single valid row are errors", arguments: [
        "", "1Missing host\t/doc\t\t70\r\n", "1Invalid host\t/doc\texample.org/path\t70\r\n",
        "1Invalid port\t/doc\texample.org\t65536\r\n", "broken\r\n", "iBad\0row\r\n",
    ])
    func invalidMenus(_ response: String) {
        #expect(throws: GopherNetworkError.invalidMenu) { try parse(response) }
    }

    @Test("An empty directory is valid, and a lone error row is an error")
    func emptyAndError() throws {
        #expect(try parse(".\r\n").isEmpty)
        #expect(throws: GopherNetworkError.server("Not found")) { try parse("3Not found\t\terror.host\t1\r\n.\r\n") }
    }

    @Test("Reads Latin-1 and DOS text as well as UTF-8")
    func encodings() throws {
        let latin = Data([0x69, 0x43, 0x61, 0x66, 0xe9, 0x09, 0x09, 0x68, 0x09, 0x31, 0x0d, 0x0a])
        #expect(try GopherMenuParser.parse(latin).first?.message == "Café")
        let dos = Data([0x69, 0xc9, 0xcd, 0xcd, 0xcd, 0xbb, 0xdb, 0xb0, 0x09, 0x09, 0x68, 0x09, 0x31, 0x0d, 0x0a])
        #expect(try GopherMenuParser.parse(dos).first?.message == "╔═══╗█░")
        #expect(try parse("i╔═══╗ é\t\th\t1\r\n").first?.message == "╔═══╗ é")
    }

    @Test("Control codes do not disturb the columns", arguments: [
        ("a\tb", "a       b"), ("12345678\tb", "12345678        b"), ("\u{1B}[1;31mred\u{1B}[0m", "red"),
        ("b\u{8}bo\u{8}old", "bold"), ("漢\tb", "漢      b"), ("plain\u{C}", "plain"),
    ])
    func cleansLines(_ line: String, _ expected: String) {
        #expect(GopherText.clean(line) == expected)
    }

    @Test("Counts terminal columns", arguments: [("abc", 3), ("╔═█", 3), ("漢字", 4), ("🙂", 2), ("e\u{301}", 1), ("⣿→", 2)])
    func countsColumns(_ line: String, _ columns: Int) {
        #expect(GopherText.columns(line) == columns)
    }
}
