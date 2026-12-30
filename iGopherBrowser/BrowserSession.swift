//
//  BrowserSession.swift
//  iGopherBrowser
//

import Foundation
import GopherHelpers
import Observation

@MainActor
@Observable
final class BrowserSession {
    private static let sidebarChildLimit = 200

    var urlText = ""
    var items: [GopherItem] = [] {
        didSet { layout = GopherPageLayout(items) }
    }
    private(set) var layout = GopherPageLayout()
    var hosts: [GopherNode] = []
    var currentLocation: GopherLocation?
    var canGoBack: Bool {
        errorMessage != nil ? !backwardStack.isEmpty : backwardStack.count > 1
    }

    var backwardStack: [GopherLocation] = []
    var forwardStack: [GopherLocation] = []
    var searchContext: SearchContext?
    var findText = ""
    var currentFindIndex = 0
    var isLoading = false
    var errorMessage: String?

    @ObservationIgnored private let fetcher: any GopherFetching
    @ObservationIgnored private let cache: any GopherResponseCaching
    @ObservationIgnored private var currentTask: Task<[GopherItem], Error>?
    @ObservationIgnored private var requestID = UUID()

    var findMatches: [Int] {
        guard findText.isEmpty == false else { return [] }
        return items.enumerated().compactMap { index, item in
            item.message.localizedCaseInsensitiveContains(findText) ? index : nil
        }
    }

    init(
        fetcher: any GopherFetching = LiveGopherFetcher(),
        cache: any GopherResponseCaching = NoGopherResponseCache()
    ) {
        self.fetcher = fetcher
        self.cache = cache
    }

    deinit {
        currentTask?.cancel()
    }

    @discardableResult
    func load(_ location: GopherLocation, clearForward: Bool = true) async -> Bool {
        guard !Task.isCancelled else { return false }
        currentTask?.cancel()
        currentTask = nil
        requestID = UUID()
        let activeRequestID = requestID

        // A search needs words before there is anything to request.
        if location.type == "7", !location.selector.contains("\t") {
            searchContext = SearchContext(host: location.host, port: location.port, selector: location.selector)
            isLoading = false
            return false
        }
        searchContext = nil

        urlText = location.displayString
        isLoading = true
        errorMessage = nil

        if let cachedItems = cache.cachedItems(for: location) {
            apply(cachedItems, for: location, clearForward: clearForward)
            isLoading = false
            return true
        }

        let task = Task { @MainActor [fetcher] in
            try await fetcher.fetch(location)
        }
        currentTask = task
        let result = await withTaskCancellationHandler {
            await task.result
        } onCancel: {
            task.cancel()
        }
        guard requestID == activeRequestID else { return false }
        currentTask = nil
        isLoading = false
        if Task.isCancelled || task.isCancelled {
            urlText = currentLocation?.displayString ?? ""
            return false
        }
        switch result {
        case .success(let response):
            cache.store(response, for: location)
            apply(response, for: location, clearForward: clearForward)
            return true
        case .failure(is CancellationError):
            urlText = currentLocation?.displayString ?? ""
            return false
        case .failure(let error):
            currentLocation = location
            errorMessage = error.localizedDescription
            items = []
            return false
        }
    }

    @discardableResult
    func goBack() async -> Bool {
        guard let current = backwardStack.last else { return false }
        if errorMessage != nil {
            return await load(current, clearForward: false)
        }
        let previousStack = backwardStack.dropLast()
        guard let previous = previousStack.last,
              await load(previous, clearForward: false) else { return false }
        backwardStack = Array(previousStack)
        forwardStack.append(current)
        return true
    }

    @discardableResult
    func goForward() async -> Bool {
        guard let next = forwardStack.last,
              await load(next, clearForward: false) else { return false }
        forwardStack.removeLast()
        return true
    }

    private func apply(_ response: [GopherItem], for location: GopherLocation, clearForward: Bool) {
        items = response
        errorMessage = nil
        currentLocation = location
        findText = ""
        currentFindIndex = 0
        if backwardStack.last != location {
            backwardStack.append(location)
        }
        if clearForward {
            forwardStack.removeAll()
        }
        mergeSidebarItems(response, for: location)
    }

    private func mergeSidebarItems(_ response: [GopherItem], for location: GopherLocation) {
        let childNodes = sidebarChildren(from: response)

        if let index = hosts.firstIndex(where: { $0.host == location.host && $0.port == location.port }) {
            if location.isRoot {
                hosts[index].selector = location.selector
                hosts[index].message = location.host
                hosts[index].children = childNodes
            } else {
                let title = existingTitle(for: location, in: hosts[index]) ?? sidebarTitle(for: location)
                let page = GopherNode(
                    host: location.host,
                    port: location.port,
                    selector: location.selector,
                    message: title,
                    item: nil,
                    children: childNodes
                )
                hosts[index].children = upserting(page, into: hosts[index].children ?? [])
            }
            return
        }

        let rootChildren: [GopherNode]
        if location.isRoot {
            rootChildren = childNodes
        } else {
            rootChildren = [
                GopherNode(
                    host: location.host,
                    port: location.port,
                    selector: location.selector,
                    message: sidebarTitle(for: location),
                    item: nil,
                    children: childNodes
                )
            ]
        }

        hosts.append(
            GopherNode(
                host: location.host,
                port: location.port,
                selector: location.isRoot ? location.selector : "",
                message: location.host,
                item: nil,
                children: rootChildren
            )
        )
    }

    private func sidebarChildren(from response: [GopherItem]) -> [GopherNode] {
        let nodes = response.compactMap { item -> GopherNode? in
            guard item.parsedItemType != .info, item.parsedItemType != .error else { return nil }
            return GopherNode(
                host: item.host,
                port: item.port,
                selector: item.selector,
                message: item.message,
                item: item,
                children: nil
            )
        }

        guard nodes.count <= Self.sidebarChildLimit else {
            return []
        }

        var seen = Set<String>()
        return nodes.filter { node in
            let key = "\(node.host):\(node.port):\(rootless(node.selector))"
            return seen.insert(key).inserted
        }
    }

    private func upserting(_ node: GopherNode, into children: [GopherNode]) -> [GopherNode] {
        var result = children
        if let index = result.firstIndex(where: { matches($0, node) }) {
            result[index] = node
        } else {
            result.append(node)
        }
        return result
    }

    private func existingTitle(for location: GopherLocation, in root: GopherNode) -> String? {
        root.children?.first(where: { child in
            child.host == location.host &&
                child.port == location.port &&
                child.selector == location.selector
        })?.message
    }

    private func sidebarTitle(for location: GopherLocation) -> String {
        location.isRoot ? location.host : location.selector
    }

    // Servers answer an empty selector and "/" with the same page.
    private func rootless(_ selector: String) -> String { selector == "/" ? "" : selector }

    private func matches(_ lhs: GopherNode, _ rhs: GopherNode) -> Bool {
        lhs.host == rhs.host &&
            lhs.port == rhs.port &&
            rootless(lhs.selector) == rootless(rhs.selector)
    }
}

struct SearchContext: Equatable {
    let host: String
    let port: Int
    let selector: String
}
