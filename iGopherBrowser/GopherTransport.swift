#if os(Linux)
import Foundation
import NIOCore
import NIOPosix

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
        maximumBytes: Int = 64 * 1_048_576, timeout: Duration? = .seconds(45),
        idleTimeout: Duration = .seconds(15)
    ) async throws -> Data {
        guard GopherMenuParser.isValidHost(host), (1...65535).contains(port), message.hasSuffix("\r\n"),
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
                return try await transfer(host, port, message, maximumBytes, timeout, idleTimeout)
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
        _ host: String, _ port: Int, _ message: String, _ maximumBytes: Int,
        _ timeout: Duration?, _ idleTimeout: Duration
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
        let deadline = Deadline(timeout: timeout, idleTimeout: idleTimeout)
        do {
            return try await channel.executeThenClose { inbound, outbound in
                try await withThrowingTaskGroup(of: Data.self) { tasks in
                    tasks.addTask {
                        while true {
                            let end = deadline.end
                            guard end > .now else { throw GopherNetworkError.timedOut }
                            try await Task.sleep(until: end, clock: .continuous)
                        }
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
                                deadline.dataArrived()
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

    /// The whole request may take `timeout`, and each wait for more data `idleTimeout`.
    private final class Deadline: @unchecked Sendable {
        private let lock = NSLock()
        private let last: ContinuousClock.Instant?
        private let idleTimeout: Duration
        nonisolated(unsafe) private var idleEnd: ContinuousClock.Instant

        nonisolated init(timeout: Duration?, idleTimeout: Duration) {
            last = timeout.map { .now + $0 }
            self.idleTimeout = idleTimeout
            idleEnd = .now + idleTimeout
        }

        nonisolated var end: ContinuousClock.Instant {
            lock.withLock { last.map { min($0, idleEnd) } ?? idleEnd }
        }

        nonisolated func dataArrived() {
            lock.withLock { idleEnd = .now + idleTimeout }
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
}
#endif
