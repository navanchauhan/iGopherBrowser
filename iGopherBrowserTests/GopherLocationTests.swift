import Testing
@testable import iGopherBrowser

struct GopherLocationTests {
    @Test("Reads addresses and gopher URLs", arguments: [
        ("gopher://example.com:70/some/path", "example.com", 70, "1", "/some/path"),
        ("localhost:7070/some/dir", "localhost", 7070, "1", "/some/dir"),
        ("example.org/posts", "example.org", 70, "1", "/posts"),
        ("just-a-hostname", "just-a-hostname", 70, "1", ""),
        ("gopher://example.com", "example.com", 70, "1", ""),
        ("gopher://example.com/", "example.com", 70, "1", ""),
        ("gopher://example.com/1/world", "example.com", 70, "1", "/world"),
        ("example.com/1/world", "example.com", 70, "1", "/world"),
        ("GOPHER://example.com/0about.txt", "example.com", 70, "0", "about.txt"),
        ("gopher://example.com/0/a%20b%25.txt", "example.com", 70, "0", "/a b%.txt"),
        ("gopher://example.com/IPhoto.PNG", "example.com", 70, "I", "Photo.PNG"),
        ("gopher://example.com/hURL:https://a.b/", "example.com", 70, "h", "URL:https://a.b/"),
        ("gopher://example.com/7/v2%09two%20words", "example.com", 70, "7", "/v2\ttwo words"),
        ("gopher://example.com/home", "example.com", 70, "1", "/home"),
        ("example.com/2024/post", "example.com", 70, "1", "/2024/post"),
        ("gopher://example.com/1/cgi?a=b#c", "example.com", 70, "1", "/cgi?a=b#c"),
        ("gopher://example.com/search%09python", "example.com", 70, "7", "/search\tpython"),
        ("example.com/search", "example.com", 70, "7", "/search"),
        ("[2001:db8::1]:7070/1/x", "2001:db8::1", 7070, "1", "/x"),
        ("example.com:99999/x", "example.com", 70, "1", "/x"),
    ])
    func parses(input: String, host: String, port: Int, type: Character, selector: String) {
        #expect(GopherLocation(input) == GopherLocation(host: host, port: port, selector: selector, type: type))
    }

    @Test("Uses the default port when the port is not a number")
    func defaultPort() {
        let location = GopherLocation("example.org:x/path", defaultPort: 72)
        #expect(location.port == 72)
        #expect(location.selector == "/path")
    }

    @Test("The shown address opens the same page when typed again", arguments: [
        ("/about", "1", "example.com:70/about"), ("", "1", "example.com:70/"),
        ("about", "1", "example.com:70/1about"), ("/1/world", "1", "example.com:70/1/1/world"),
        ("/2024/x", "1", "example.com:70/2024/x"), ("/a%20b", "1", "example.com:70/a%2520b"),
        ("/search\ttwo words", "7", "example.com:70/search%09two%20words"),
        ("/search", "1", "example.com:70/1/search"), ("1/x", "1", "gopher://example.com:70/11/x"),
        ("/about.txt", "0", "example.com:70/0/about.txt"), ("\tquery", "7", "example.com:70/7%09query"),
    ])
    func roundTrips(selector: String, type: Character, shown: String) {
        let location = GopherLocation(host: "example.com", selector: selector, type: type)
        #expect(location.displayString == shown)
        #expect(GopherLocation(shown) == location)
    }

    @Test("Shares RFC 4266 URLs", arguments: [
        ("/about", "1", "gopher://example.com:70/1/about"), ("", "1", "gopher://example.com:70/"),
        ("a b?.txt", "0", "gopher://example.com:70/0a%20b%3F.txt"),
    ])
    func formatsURLs(selector: String, type: Character, url: String) {
        #expect(GopherLocation(host: "example.com", selector: selector, type: type).gopherURL.absoluteString == url)
    }

    @Test("Proxy links include the item type, which the proxy needs")
    func proxyLinks() {
        let url = GopherLocation(host: "example.com", selector: "/about").shareURL(throughProxy: true)
        #expect(url.absoluteString == "https://gopher.navan.dev/example.com:70/1/about")
    }

    @Test("Requests send the exact selector, or just the words when a search has none")
    func requests() {
        #expect(GopherLocation(host: "h", selector: "a%20/ b").request == "a%20/ b")
        #expect(GopherLocation(host: "h", selector: "/v2\tcats", type: "7").request == "/v2\tcats")
        #expect(GopherLocation(host: "h", selector: "\tcats", type: "7").request == "cats")
    }

    @Test("Search words stay out of telemetry", arguments: [
        ("my secret words", "gopher.floodgap.com:70/7/v2/vs"),
        ("example.com/7/find%09secret", "example.com:70/7/find"),
        ("example.com/1/about", "example.com:70/about"),
    ])
    func searchWordsRemoved(typed: String, reported: String) {
        #expect(GopherLocation.typed(typed).withoutSearchWords.displayString == reported)
    }
}
