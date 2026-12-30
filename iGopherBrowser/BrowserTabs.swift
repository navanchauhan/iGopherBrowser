//
//  BrowserTabs.swift
//  iGopherBrowser
//

import Foundation
import Observation

/// The open tabs, and which one or two of them are on screen.
@MainActor
@Observable
final class BrowserTabs {
    struct Tab: Identifiable {
        let id = UUID()
        let session: BrowserSession
    }

    private(set) var tabs: [Tab]
    /// The tabs shown side by side, or just one.
    private(set) var panes: [UUID]
    /// The tab that toolbar buttons and the library act on.
    private(set) var activeID: UUID

    @ObservationIgnored private let makeSession: @MainActor () -> BrowserSession
    @ObservationIgnored private let defaults: UserDefaults?
    private static let key = "openTabs.v1"

    /// Whether the list of tabs is open. It has to outlive the page that opened it.
    var isListShown = false

    var active: Tab { tabs.first { $0.id == activeID } ?? tabs[0] }
    var isSplit: Bool { panes.count == 2 }

    init(
        defaults: UserDefaults? = LaunchConfiguration.isUITesting ? nil : .standard,
        makeSession: @escaping @MainActor () -> BrowserSession = { BrowserSession(cache: PageStore.shared) }
    ) {
        self.defaults = defaults
        self.makeSession = makeSession
        let saved = defaults?.data(forKey: Self.key).flatMap { try? JSONDecoder().decode(Saved.self, from: $0) }
        var tabs = (saved?.addresses ?? []).map { address in
            let session = makeSession()
            session.request = .init(location: GopherLocation(address))
            return Tab(session: session)
        }
        // A single tab starts at home instead, like it always has.
        if tabs.count < 2 { tabs = [Tab(session: makeSession())] }
        self.tabs = tabs
        let active = tabs[min(max(saved?.active ?? 0, 0), tabs.count - 1)].id
        activeID = active
        panes = [active]
    }

    init(session: BrowserSession) {
        defaults = nil
        makeSession = { BrowserSession() }
        let tab = Tab(session: session)
        tabs = [tab]
        activeID = tab.id
        panes = [tab.id]
    }

    /// Opens a page in the active tab.
    func open(_ location: GopherLocation, from source: PageSource = .network) {
        active.session.request = .init(location: location, source: source)
    }

    /// Without a page, the new tab opens the home page.
    @discardableResult
    func newTab(_ location: GopherLocation? = nil, isSelected: Bool = true) -> UUID {
        let tab = Tab(session: makeSession())
        tab.session.request = location.map { .init(location: $0) }
        let index = tabs.firstIndex { $0.id == activeID }.map { $0 + 1 } ?? tabs.endIndex
        tabs.insert(tab, at: index)
        if isSelected { select(tab.id) }
        return tab.id
    }

    /// Shows a tab in the active pane, or moves to the pane that already shows it.
    func select(_ id: UUID) {
        guard id != activeID, tabs.contains(where: { $0.id == id }) else { return }
        if !panes.contains(id), let index = panes.firstIndex(of: activeID) {
            panes[index] = id
        }
        activeID = id
    }

    func close(_ id: UUID) {
        guard let index = tabs.firstIndex(where: { $0.id == id }) else { return }
        if tabs.count == 1 { tabs.append(Tab(session: makeSession())) }
        tabs.remove(at: index)
        if isSplit { panes.removeAll { $0 == id } }
        if panes == [id] { panes = [tabs[min(index, tabs.count - 1)].id] }
        if !panes.contains(activeID) { activeID = panes[0] }
    }

    /// Shows a page next to the current one, or the next tab if there is no page.
    func openBeside(_ location: GopherLocation? = nil) {
        if isSplit {
            if let location, let other = panes.first(where: { $0 != activeID }) {
                tabs.first { $0.id == other }?.session.request = .init(location: location)
            }
            return
        }
        let current = activeID
        let index = tabs.firstIndex { $0.id == current } ?? 0
        if location == nil, tabs.count > 1 {
            panes = [current, tabs[(index + 1) % tabs.count].id]
        } else {
            panes = [current, newTab(location, isSelected: false)]
        }
    }

    func closeSplit() {
        panes = [activeID]
    }

    // MARK: Saving

    private struct Saved: Codable, Equatable {
        var addresses: [String]
        var active: Int
    }

    /// Changes whenever there is something new to save.
    var savedState: String {
        tabs.map { $0.session.address?.gopherURL.absoluteString ?? "" }.joined(separator: "\n") + activeID.uuidString
    }

    func save() {
        guard let defaults else { return }
        let open = tabs.filter { $0.session.address != nil }
        let saved = Saved(addresses: open.compactMap { $0.session.address?.gopherURL.absoluteString },
                          active: open.firstIndex { $0.id == activeID } ?? 0)
        defaults.set(try? JSONEncoder().encode(saved), forKey: Self.key)
    }
}
