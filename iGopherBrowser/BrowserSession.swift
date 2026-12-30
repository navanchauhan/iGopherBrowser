//
//  BrowserSession.swift
//  iGopherBrowser
//

import Foundation
import GopherHelpers
import Observation

/// Where a page should come from.
enum PageSource {
    /// The server, or a stored copy if it can't be reached.
    case network
    /// This session's memory or a stored copy, so that going back is instant.
    case recent
    /// The copy kept for reading offline.
    case kept
}

/// A file opened on top of the page.
struct OpenFile: Hashable {
    var location: GopherLocation
    var title: String
    var source = PageSource.network
}

@MainActor
@Observable
final class BrowserSession {
    /// A page that something outside the browser view wants to show.
    struct Request: Identifiable {
        let id = UUID()
        var location: GopherLocation
        var source = PageSource.network
    }

    /// Asks the view to scroll. Each request is different, even to the same row.
    struct ScrollTarget: Equatable {
        let id = UUID()
        var row: Int
    }

    private struct Snapshot {
        var items: [GopherItem]
        var row: Int
        var savedAt: Date?
    }

    private static let sidebarChildLimit = 200

    var urlText = ""
    var items: [GopherItem] = [] {
        didSet { layout = GopherPageLayout(items) }
    }
    private(set) var layout = GopherPageLayout()
    var hosts: [GopherNode] = []
    var currentLocation: GopherLocation?
    var canGoBack: Bool {
        !files.isEmpty || (errorMessage != nil ? !backwardStack.isEmpty : backwardStack.count > 1)
    }

    var backwardStack: [GopherLocation] = []
    var forwardStack: [GopherLocation] = []
    var searchContext: SearchContext?
    var findText = ""
    var currentFindIndex = 0
    var isLoading = false
    var errorMessage: String?
    /// The error behind `errorMessage`.
    private(set) var failure: (any Error)?
    /// When the page on screen was stored, if it did not come from the server just now.
    private(set) var savedCopyDate: Date?
    /// Files opened on top of the page.
    var files: [OpenFile] = []
    var request: Request?
    private(set) var scrollTarget: ScrollTarget?
    private var destination: GopherLocation?

    /// The page that is open or on its way.
    var address: GopherLocation? { currentLocation ?? destination ?? request?.location }

    /// Keeps the address, so that a new tab doesn't open home while its page is on the way.
    func takeRequest() -> Request? {
        guard let request else { return nil }
        destination = request.location
        self.request = nil
        return request
    }

    @ObservationIgnored private var visibleRows: Set<Int> = []
    @ObservationIgnored private var topRow = 0
    @ObservationIgnored private var rowUpdate: Task<Void, Never>?
    @ObservationIgnored private var snapshots: [GopherLocation: Snapshot] = [:]
    @ObservationIgnored private var snapshotOrder: [GopherLocation] = []
    @ObservationIgnored private let snapshotLimit: Int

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
        cache: any GopherResponseCaching = NoGopherResponseCache(),
        snapshotLimit: Int = 30
    ) {
        self.snapshotLimit = snapshotLimit
        self.fetcher = fetcher
        self.cache = cache
    }

    deinit {
        currentTask?.cancel()
    }

    @discardableResult
    func load(
        _ location: GopherLocation, clearForward: Bool = true, from source: PageSource = .network
    ) async -> Bool {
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

        let isReload = location == currentLocation
        takeSnapshot()
        destination = location
        urlText = location.displayString
        isLoading = true
        errorMessage = nil
        failure = nil

        if source == .recent, let snapshot = snapshots[location] {
            apply(snapshot.items, for: location, clearForward: clearForward, savedAt: snapshot.savedAt)
            scroll(to: snapshot.row)
            isLoading = false
            return true
        }
        if source != .network, let page = cache.cachedPage(for: location) {
            apply(page.items, for: location, clearForward: clearForward, savedAt: page.savedAt)
            scroll(to: 0)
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
            // Pulling to refresh keeps your place.
            if !isReload { scroll(to: 0) }
            return true
        case .failure(is CancellationError):
            urlText = currentLocation?.displayString ?? ""
            return false
        case .failure(let error):
            // A server that answers with an error knows better than an old copy.
            if !Self.isAnswer(error), let page = cache.cachedPage(for: location) {
                apply(page.items, for: location, clearForward: clearForward, savedAt: page.savedAt)
                if !isReload { scroll(to: 0) }
                return true
            }
            currentLocation = location
            savedCopyDate = nil
            errorMessage = error.localizedDescription
            failure = error
            items = []
            return false
        }
    }

    @discardableResult
    func goBack() async -> Bool {
        if !files.isEmpty {
            files.removeLast()
            return false
        }
        guard let current = backwardStack.last else { return false }
        if errorMessage != nil {
            return await load(current, clearForward: false, from: .recent)
        }
        let previousStack = backwardStack.dropLast()
        guard let previous = previousStack.last,
              await load(previous, clearForward: false, from: .recent) else { return false }
        backwardStack = Array(previousStack)
        forwardStack.append(current)
        return true
    }

    @discardableResult
    func goForward() async -> Bool {
        guard let next = forwardStack.last,
              await load(next, clearForward: false, from: .recent) else { return false }
        forwardStack.removeLast()
        return true
    }

    private static func isAnswer(_ error: Error) -> Bool {
        guard case GopherNetworkError.server = error else { return false }
        return true
    }

    // MARK: Position

    func rowAppeared(_ row: Int) {
        visibleRows.insert(row)
        updateTopRow()
    }

    func rowDisappeared(_ row: Int) {
        visibleRows.remove(row)
        updateTopRow()
    }

    /// Waits until the rows settle. When a list goes away or a new one replaces it, all rows
    /// change at once, and that is not scrolling.
    private func updateTopRow() {
        guard rowUpdate == nil else { return }
        rowUpdate = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(100))
            guard !Task.isCancelled, let self else { return }
            rowUpdate = nil
            if let row = visibleRows.min() { topRow = row }
        }
    }

    /// Call when a new list shows the page, for example after switching tabs.
    func restoreScrollPosition() { scroll(to: topRow) }

    private func scroll(to row: Int) {
        rowUpdate?.cancel()
        rowUpdate = nil
        topRow = row
        scrollTarget = ScrollTarget(row: row)
    }

    private func takeSnapshot() {
        guard let currentLocation, errorMessage == nil, !items.isEmpty, snapshotLimit > 0 else { return }
        snapshots[currentLocation] = Snapshot(items: items, row: topRow, savedAt: savedCopyDate)
        snapshotOrder.removeAll { $0 == currentLocation }
        snapshotOrder.append(currentLocation)
        if snapshotOrder.count > snapshotLimit { snapshots[snapshotOrder.removeFirst()] = nil }
    }

    private func apply(
        _ response: [GopherItem], for location: GopherLocation, clearForward: Bool, savedAt: Date? = nil
    ) {
        savedCopyDate = savedAt
        items = response
        errorMessage = nil
        failure = nil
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
