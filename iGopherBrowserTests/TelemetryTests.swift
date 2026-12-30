import Foundation
import GopherHelpers
import Testing
@testable import iGopherBrowser

@MainActor
struct TelemetryTests {
    @Test("A failed page reports only the kind of failure", arguments: [
        (GopherNetworkError.cannotConnect("secret.example"), "cannotConnect"),
        (.server("No such file: /secret"), "serverError"),
        (.tooLarge(5), "tooLarge"),
    ])
    func failures(error: GopherNetworkError, reason: String) {
        let event = Telemetry.Event.pageFailed(.init(error))
        #expect(event.name == "applicationRequestError")
        #expect(event.parameters == ["reason": reason])
    }

    @Test("Unknown errors keep their message to themselves")
    func unknownError() {
        let error = NSError(domain: "/secret", code: 1, userInfo: [NSLocalizedDescriptionKey: "secret"])
        #expect(Telemetry.Event.pageFailed(.init(error)).parameters == ["reason": "other"])
    }

    @Test("Other events carry nothing", arguments: [
        Telemetry.Event.launched, .pressedGo, .pressedHome, .searchUnavailable, .unknownFileType, .savedFile,
    ])
    func plainEvents(event: Telemetry.Event) {
        #expect(event.parameters.isEmpty)
    }

    @Test("A session remembers why its page failed until the next one loads")
    func sessionFailure() async {
        let session = BrowserSession(fetcher: FailingFetcher())
        await session.load(GopherLocation(host: "secret.example", selector: "/broken"))
        #expect(Telemetry.Failure(session.failure) == .cannotConnect)
        await session.load(GopherLocation(host: "secret.example", selector: "/"))
        #expect(session.failure == nil)
    }

    #if !os(Linux)
    @Test("Unsent events from older versions are deleted once, and always after opting out")
    func unsentEvents() throws {
        let suite = "TelemetryTests-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        let file = FileManager.default.temporaryDirectory.appending(path: suite)
        defer {
            defaults.removePersistentDomain(forName: suite)
            try? FileManager.default.removeItem(at: file)
        }
        func remains(optedOut: Bool) throws -> Bool {
            try Data("[]".utf8).write(to: file)
            Telemetry.discardUnsentEvents(optedOut: optedOut, defaults: defaults, file: file)
            return FileManager.default.fileExists(atPath: file.path)
        }
        #expect(try !remains(optedOut: false))
        #expect(try remains(optedOut: false))
        #expect(try !remains(optedOut: true))
    }
    #endif
}

private struct FailingFetcher: GopherFetching {
    func fetch(_ location: GopherLocation) async throws -> [GopherItem] {
        if location.selector == "/broken" { throw GopherNetworkError.cannotConnect(location.host) }
        return []
    }
}
