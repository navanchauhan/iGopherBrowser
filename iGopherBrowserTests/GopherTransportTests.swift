#if os(Linux)
import Foundation
import Glibc
import Testing
@testable import iGopherBrowser

struct GopherTransportTests {
    @Test func parsesDirectoriesAndPreservesBlankInfoRows() throws {
        let menu = "i\t\terror.host\t1\r\n1Docs\t/docs\texample.org\t70   \r\n"
        for ending in ["", ".\r\n"] {
            let items = try LinuxGopherClient.parseMenu(Data((menu + ending).utf8))
            #expect(items.map(\.message) == ["", "Docs"])
            #expect(items.last?.selector == "/docs")
            #expect(items.last?.host == "example.org")
            #expect(items.last?.port == 70)
        }
    }

    @Test(arguments: [
        "", "1Truncated\t/docs\texample.org\t70", "1Missing host\t/doc\t\t70\r\n",
        "1Invalid host\t/doc\texample.org/path\t70\r\n",
        "1Invalid port\t/doc\texample.org\t65536\r\n", "broken\r\n", "iBad\0row\r\n"
    ])
    func malformedMenus(_ response: String) {
        #expect(throws: GopherNetworkError.invalidMenu) {
            try LinuxGopherClient.parseMenu(Data(response.utf8))
        }
    }

    @Test func invalidEncodingAndServerErrors() {
        #expect(throws: GopherNetworkError.invalidMenu) {
            try LinuxGopherClient.parseMenu(Data([0xff, 10]))
        }
        #expect(throws: GopherNetworkError.server("Not found")) {
            try LinuxGopherClient.parseMenu(Data("3Not found\t\terror.host\t1\r\n.\r\n".utf8))
        }
    }

    @Test func refusesInvalidRequestsAndUnreachablePorts() async throws {
        let server = try LoopbackSocket()
        let client = LinuxGopherClient()
        defer { client.shutdown() }
        await #expect(throws: GopherNetworkError.invalidRequest) {
            try await client.sendRawRequest(to: "127.0.0.1", port: server.port, message: "/\r\nbad\r\n")
        }
        await #expect(throws: GopherNetworkError.cannotConnect("127.0.0.1")) {
            try await client.sendRawRequest(to: "127.0.0.1", port: server.port, message: "/\r\n")
        }
    }

    enum Response: CaseIterable, Sendable { case complete, reset, stall, cancel, shutdown, tooLarge }

    @Test(arguments: Response.allCases)
    func download(_ response: Response) async throws {
        let server = try LoopbackSocket()
        try #require(listen(server.fd, 1) == 0)
        let client = LinuxGopherClient()
        defer { client.shutdown() }
        let transfer = Task {
            try await client.sendRawRequest(
                to: "127.0.0.1", port: server.port, message: "/file\r\n",
                maximumBytes: response == .tooLarge ? 3 : 64,
                timeout: response == .stall ? .milliseconds(500) : .seconds(5)
            )
        }
        // The peer blocks on socket calls. Run it off Swift's cooperative threads so that
        // parallel cases cannot starve the client they are waiting for.
        async let peer: Void = withCheckedThrowingContinuation { continuation in
            Thread.detachNewThread {
                continuation.resume(with: Result {
                    try server.serve(response) {
                        if case .shutdown = response { client.shutdown() }
                        else { transfer.cancel() }
                    }
                })
            }
        }
        switch response {
        case .complete:
            let data = try await transfer.value
            #expect(data == Data("payload".utf8))
        case .cancel, .shutdown:
            await #expect(throws: CancellationError.self) { try await transfer.value }
        case .reset:
            await #expect(throws: GopherNetworkError.interrupted) { try await transfer.value }
        case .stall:
            await #expect(throws: GopherNetworkError.timedOut) { try await transfer.value }
        case .tooLarge:
            await #expect(throws: GopherNetworkError.tooLarge(3)) { try await transfer.value }
        }
        try await peer
    }

    @Test func shutdownDoesNotWaitForAPendingConnection() async throws {
        let client = LinuxGopherClient()
        // TEST-NET-1 is reserved, so packets are dropped and the connection stays pending.
        let transfer = Task {
            try await client.sendRawRequest(to: "192.0.2.1", port: 70, message: "/\r\n")
        }
        try await Task.sleep(for: .milliseconds(300))
        let elapsed = ContinuousClock().measure { client.shutdown() }
        #expect(elapsed < .seconds(2))
        await #expect(throws: (any Error).self) { try await transfer.value }
    }
}

private final class LoopbackSocket: Sendable {
    let fd: Int32
    let port: Int

    init() throws {
        let socketFD = socket(AF_INET, Int32(SOCK_STREAM.rawValue), 0)
        try #require(socketFD >= 0)
        var address = sockaddr_in()
        address.sin_family = sa_family_t(AF_INET)
        address.sin_addr.s_addr = inet_addr("127.0.0.1")
        var size = socklen_t(MemoryLayout<sockaddr_in>.size)
        let bound = withUnsafeMutablePointer(to: &address) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                bind(socketFD, $0, size) == 0 && getsockname(socketFD, $0, &size) == 0
            }
        }
        if !bound { close(socketFD) }
        try #require(bound)
        fd = socketFD
        port = Int(UInt16(bigEndian: address.sin_port))
    }

    deinit { close(fd) }

    nonisolated func serve(_ response: GopherTransportTests.Response, cancel: () -> Void) throws {
        func waitForData(_ descriptor: Int32) throws {
            var event = pollfd(fd: descriptor, events: Int16(POLLIN), revents: 0)
            try #require(poll(&event, 1, 3_000) == 1)
        }

        try waitForData(fd)
        let connection = accept(fd, nil, nil)
        try #require(connection >= 0)
        defer { close(connection) }
        var request = [UInt8](repeating: 0, count: 7)
        try waitForData(connection)
        var deadline = timeval(tv_sec: 3, tv_usec: 0)
        let timeoutSize = socklen_t(MemoryLayout<timeval>.size)
        try #require(setsockopt(connection, SOL_SOCKET, SO_RCVTIMEO, &deadline, timeoutSize) == 0)
        try #require(recv(connection, &request, 7, Int32(MSG_WAITALL)) == 7)
        #expect(request == Array("/file\r\n".utf8))
        try #require(send(connection, "payload", 7, Int32(MSG_NOSIGNAL)) == 7)
        switch response {
        case .complete: break
        case .reset:
            var reset = linger(l_onoff: 1, l_linger: 0)
            let length = socklen_t(MemoryLayout<linger>.size)
            try #require(setsockopt(connection, SOL_SOCKET, SO_LINGER, &reset, length) == 0)
        case .stall, .cancel, .shutdown, .tooLarge:
            if case .cancel = response { cancel() }
            if case .shutdown = response { cancel() }
            try waitForData(connection)
            // Closing a socket with unread bytes may send a reset instead of FIN.
            let result = recv(connection, &request, 1, 0)
            let closed = result == 0 || (result == -1 && errno == ECONNRESET)
            #expect(closed)
        }
    }
}
#endif
