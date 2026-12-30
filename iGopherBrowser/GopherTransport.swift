#if os(Linux)
import Foundation
import GopherHelpers
import NIOCore
import NIOPosix

enum GopherNetworkError: LocalizedError, Equatable {
    case invalidRequest
    case cannotConnect(String)
    case timedOut
    case interrupted
    case tooLarge(Int)
    case invalidMenu
    case server(String)

    var errorDescription: String? {
        switch self {
        case .invalidRequest: "The server address, port, or selector is invalid."
        case .cannotConnect(let host): "Could not connect to \(host). Check the address and your network."
        case .timedOut: "The server took too long to respond. Try again."
        case .interrupted: "The connection was interrupted. Try again."
        case .tooLarge(let limit): "The response exceeds the \(limit / 1_048_576) MiB size limit."
        case .invalidMenu: "The server returned an incomplete or invalid Gopher directory."
        case .server(let message): "The server reported an error: \(message)"
        }
    }
}

// The lock protects admission and cancellation. Keep the event loop alive
// until executeThenClose has finished for every in-flight request.
final class LinuxGopherClient: @unchecked Sendable {
    private let group = MultiThreadedEventLoopGroup(numberOfThreads: 1)

    private let lock = NSLock()
    private let pending = DispatchGroup()
    nonisolated(unsafe) private var requests: [UUID: Task<Data, Error>]? = [:]

    nonisolated func shutdown() {
        let running = lock.withLock {
            let current = requests
            requests = nil
            return current
        }
        guard let running else { return }
        for request in running.values { request.cancel() }
        // Cancelling closes sockets promptly, but a system DNS lookup cannot be interrupted.
        // This runs on the main thread while quitting, so never let one hold the app open.
        guard pending.wait(timeout: .now() + 1) == .success else { return }
        do { try group.syncShutdownGracefully() }
        catch { NSLog("Gopher shutdown failed: %@", error.localizedDescription) }
    }

    nonisolated func sendRawRequest(
        to host: String, port: Int, message: String,
        maximumBytes: Int = 64 * 1_048_576, timeout: Duration = .seconds(45)
    ) async throws -> Data {
        guard Self.validHost(host), (1...65535).contains(port), message.hasSuffix("\r\n"),
              !message.utf8.dropLast(2).contains(where: { $0 == 0 || $0 == 10 || $0 == 13 })
        else { throw GopherNetworkError.invalidRequest }
        try Task.checkCancellation()
        let id = UUID()
        let task = try lock.withLock {
            guard requests != nil else { throw CancellationError() }
            pending.enter()
            let task = Task.detached { [self] in
                defer {
                    lock.withLock { requests?[id] = nil }
                    pending.leave()
                }
                return try await transfer(host, port, message, maximumBytes, timeout)
            }
            requests?[id] = task
            return task
        }
        return try await withTaskCancellationHandler {
            try await task.value
        } onCancel: {
            task.cancel()
        }
    }

    private nonisolated func transfer(
        _ host: String, _ port: Int, _ message: String, _ maximumBytes: Int, _ timeout: Duration
    ) async throws -> Data {
        try Task.checkCancellation()
        let channel: NIOAsyncChannel<ByteBuffer, ByteBuffer>
        let connecting = ConnectingChannels()
        do {
            channel = try await withTaskCancellationHandler {
                try await ClientBootstrap(group: group)
                    .connectTimeout(.seconds(8))
                    .channelInitializer { channel in
                        channel.eventLoop.makeCompletedFuture { try connecting.add(channel) }
                    }
                    .connect(host: host, port: port) { channel in
                        channel.eventLoop.makeCompletedFuture {
                            try NIOAsyncChannel<ByteBuffer, ByteBuffer>(wrappingChannelSynchronously: channel)
                        }
                    }
            } onCancel: {
                connecting.cancel()
            }
        } catch {
            try Task.checkCancellation()
            if case ChannelError.connectTimeout = error { throw GopherNetworkError.timedOut }
            throw GopherNetworkError.cannotConnect(host)
        }
        do {
            return try await channel.executeThenClose { inbound, outbound in
                try await withThrowingTaskGroup(of: Data.self) { tasks in
                    tasks.addTask {
                        try await Task.sleep(for: timeout)
                        throw GopherNetworkError.timedOut
                    }
                    tasks.addTask {
                        try await withTaskCancellationHandler {
                            try Task.checkCancellation()
                            try await outbound.write(ByteBuffer(string: message))
                            var data = Data()
                            for try await buffer in inbound {
                                guard buffer.readableBytes <= maximumBytes - data.count else {
                                    throw GopherNetworkError.tooLarge(maximumBytes)
                                }
                                data.append(contentsOf: buffer.readableBytesView)
                            }
                            try Task.checkCancellation()
                            return data
                        } onCancel: {
                            channel.channel.close(promise: nil)
                        }
                    }
                    defer { tasks.cancelAll() }
                    return try await tasks.next()!
                }
            }
        } catch {
            try Task.checkCancellation()
            if let error = error as? GopherNetworkError { throw error }
            throw GopherNetworkError.interrupted
        }
    }

    // NIO's connect ignores task cancellation. Closing the sockets it opens makes it return.
    private final class ConnectingChannels: @unchecked Sendable {
        private let lock = NSLock()
        nonisolated(unsafe) private var channels: [any Channel]? = []

        nonisolated init() {}

        nonisolated func add(_ channel: any Channel) throws {
            try lock.withLock {
                guard channels != nil else { throw CancellationError() }
                channels?.append(channel)
            }
        }

        nonisolated func cancel() {
            let open = lock.withLock {
                defer { channels = nil }
                return channels
            }
            for channel in open ?? [] { channel.close(promise: nil) }
        }
    }

    nonisolated private static func validHost(_ host: String) -> Bool {
        !host.isEmpty && host.rangeOfCharacter(
            from: CharacterSet.whitespacesAndNewlines.union(.controlCharacters)
                .union(CharacterSet(charactersIn: "/@?#"))
        ) == nil
    }

    nonisolated static func parseMenu(_ data: Data) throws -> [GopherItem] {
        guard let text = String(data: data, encoding: .utf8), !text.contains("\0"),
              text.utf8.last == 10 || text == "." else { throw GopherNetworkError.invalidMenu }

        var items: [GopherItem] = []
        var serverError: String?
        // Some servers close after the final complete row without sending a dot.
        let lines = text.split(maxSplits: 20_001, whereSeparator: { $0 == "\r\n" || $0 == "\n" })
        for line in lines {
            try Task.checkCancellation()
            if line == "." { break }
            guard items.count < 20_000, !line.contains("\r") else { throw GopherNetworkError.invalidMenu }
            let fields = line.split(separator: "\t", maxSplits: 4, omittingEmptySubsequences: false)
            let code = String(fields[0].prefix(1))
            var item = GopherItem(rawLine: String(line))
            item.message = String(fields[0].dropFirst())
            item.parsedItemType = getGopherFileType(item: code)
            if code == "3" {
                serverError = item.message
                item.parsedItemType = .info
            } else if code != "i" {
                guard !code.isEmpty, fields.count >= 4, validHost(String(fields[2])),
                      let port = Int(fields[3].trimmingCharacters(in: .whitespaces)), (1...65535).contains(port)
                else { throw GopherNetworkError.invalidMenu }
                item.host = String(fields[2])
                item.port = port
                item.selector = String(fields[1])
            }
            items.append(item)
        }
        if let serverError, items.allSatisfy({ $0.parsedItemType == .info }) {
            throw GopherNetworkError.server(serverError)
        }
        guard !items.isEmpty || text.hasPrefix(".") else { throw GopherNetworkError.invalidMenu }
        return items
    }
}
#endif
