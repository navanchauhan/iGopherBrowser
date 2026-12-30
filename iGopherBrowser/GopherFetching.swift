//
//  GopherFetching.swift
//  iGopherBrowser
//

import Foundation
import GopherHelpers
#if !os(Linux)
import SwiftGopherClient
#endif

/// Every request to a Gopher server goes through here, with limits that suit its purpose.
enum GopherNetwork {
    enum Purpose {
        case menu, file, check

        /// The most bytes to accept.
        nonisolated var maximumBytes: Int {
            switch self {
            case .menu: 4 * 1_048_576
            case .file: 64 * 1_048_576
            case .check: 1_048_576
            }
        }

        /// Seconds for the whole request. Large files may take as long as they keep arriving.
        nonisolated var timeout: Double? {
            switch self {
            case .menu: 45
            case .file: nil
            case .check: 12
            }
        }

        /// Seconds to wait for a connection or for more data.
        nonisolated var idleTimeout: Double { self == .check ? 8 : 15 }
    }

    // Each client owns a NIO event loop group. Share it across view rebuilds
    // and file destinations instead of creating one thread pool per row.
    #if os(Linux)
    nonisolated static let client = LinuxGopherClient()
    #else
    nonisolated(unsafe) static let client = GopherClient()
    #endif

    nonisolated static func data(for location: GopherLocation, purpose: Purpose) async throws -> Data {
        guard GopherMenuParser.isValidHost(location.host), (1...65535).contains(location.port),
              !location.request.contains(where: { "\r\n\0".contains($0) || $0 == "\r\n" })
        else { throw GopherNetworkError.invalidRequest }
        #if os(Linux)
        return try await client.sendRawRequest(
            to: location.host, port: location.port, message: "\(location.request)\r\n",
            maximumBytes: purpose.maximumBytes, timeout: purpose.timeout.map { .seconds($0) },
            idleTimeout: .seconds(purpose.idleTimeout)
        )
        #else
        do {
            return try await client.sendRawRequest(
                to: location.host, port: location.port, message: "\(location.request)\r\n",
                limits: GopherRequestLimits(timeout: purpose.timeout, idleTimeout: purpose.idleTimeout,
                                            maxResponseSize: purpose.maximumBytes)
            )
        } catch let error as GopherClientError {
            throw GopherNetworkError(error, host: location.host)
        }
        #endif
    }
}

#if !os(Linux)
extension GopherNetworkError {
    nonisolated init(_ error: GopherClientError, host: String) {
        self = switch error {
        case .timedOut: .timedOut
        case .responseTooLarge(let limit): .tooLarge(limit)
        case .invalidPort: .invalidRequest
        case .cannotConnect, .resolveFailed, .socketFailed, .connectFailed: .cannotConnect(host)
        default: .interrupted
        }
    }
}
#endif

protocol GopherFetching {
    func fetch(_ location: GopherLocation) async throws -> [GopherItem]
}

struct LiveGopherFetcher: GopherFetching {
    nonisolated init() {}

    nonisolated func fetch(_ location: GopherLocation) async throws -> [GopherItem] {
        try GopherMenuParser.parse(try await GopherNetwork.data(for: location, purpose: .menu))
    }
}

struct CachedPage {
    var items: [GopherItem]
    var savedAt: Date
}

@MainActor
protocol GopherResponseCaching {
    func cachedPage(for location: GopherLocation) -> CachedPage?
    func store(_ items: [GopherItem], for location: GopherLocation)
}

struct NoGopherResponseCache: GopherResponseCaching {
    nonisolated init() {}

    func cachedPage(for location: GopherLocation) -> CachedPage? { nil }
    func store(_ items: [GopherItem], for location: GopherLocation) {}
}
