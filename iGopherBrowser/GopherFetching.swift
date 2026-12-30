//
//  GopherFetching.swift
//  iGopherBrowser
//

import GopherHelpers
#if !os(Linux)
import SwiftGopherClient
#endif

protocol GopherFetching {
    func fetch(_ location: GopherLocation) async throws -> [GopherItem]
}

struct LiveGopherFetcher: GopherFetching {
    nonisolated init() {}

    // Each client owns a NIO event loop group. Share it across view rebuilds
    // and file destinations instead of creating one thread pool per row.
    #if os(Linux)
    nonisolated static let client = LinuxGopherClient()

    nonisolated func fetch(_ location: GopherLocation) async throws -> [GopherItem] {
        let data = try await Self.client.sendRawRequest(
            to: location.host, port: location.port, message: "\(location.request)\r\n",
            maximumBytes: 4 * 1_048_576
        )
        return try GopherMenuParser.parse(data)
    }
    #else
    static let client = GopherClient()

    func fetch(_ location: GopherLocation) async throws -> [GopherItem] {
        let data = try await Self.client.sendRawRequest(
            to: location.host, port: location.port, message: "\(location.request)\r\n"
        )
        return try GopherMenuParser.parse(data)
    }
    #endif
}

protocol GopherResponseCaching {
    func cachedItems(for location: GopherLocation) -> [GopherItem]?
    func store(_ items: [GopherItem], for location: GopherLocation)
}

struct NoGopherResponseCache: GopherResponseCaching {
    nonisolated init() {}

    func cachedItems(for location: GopherLocation) -> [GopherItem]? { nil }
    func store(_ items: [GopherItem], for location: GopherLocation) {}
}
