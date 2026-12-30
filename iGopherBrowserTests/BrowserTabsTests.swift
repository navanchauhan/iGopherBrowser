import Foundation
import Testing
@testable import iGopherBrowser

@MainActor
struct BrowserTabsTests {
    private let a = GopherLocation(host: "a.com")
    private let b = GopherLocation(host: "b.com", selector: "/x y", type: "0")

    private func makeTabs(_ defaults: UserDefaults? = nil) -> BrowserTabs {
        BrowserTabs(defaults: defaults) { BrowserSession() }
    }

    @Test("New tabs open next to the current one, and closing shows a neighbour")
    func openAndClose() {
        let tabs = makeTabs()
        let first = tabs.activeID
        let second = tabs.newTab(a)
        #expect(tabs.activeID == second && tabs.panes == [second])
        #expect(tabs.active.session.address == a)
        // The page keeps its address while it loads.
        #expect(tabs.active.session.takeRequest()?.location == a)
        #expect(tabs.active.session.request == nil)
        #expect(tabs.active.session.address == a)
        tabs.select(first)
        let third = tabs.newTab(b, isSelected: false)
        #expect(tabs.tabs.map(\.id) == [first, third, second])
        #expect(tabs.activeID == first)
        tabs.close(first)
        #expect(tabs.activeID == third && tabs.panes == [third])
        tabs.close(second)
        tabs.close(third)
        // There is always a tab, and it starts at home.
        #expect(tabs.tabs.count == 1)
        #expect(tabs.active.session.address == nil)
        #expect(tabs.panes == [tabs.activeID])
    }

    @Test("Side by side shows two different tabs, and closing one leaves the other")
    func split() {
        let tabs = makeTabs()
        let first = tabs.activeID
        tabs.openBeside(a)
        let second = tabs.tabs[1].id
        #expect(tabs.panes == [first, second])
        #expect(tabs.activeID == first)
        // A second link reuses the other page.
        tabs.openBeside(b)
        #expect(tabs.tabs.count == 2)
        #expect(tabs.tabs[1].session.address == b)
        // Another tab takes the active side, never both.
        let third = tabs.newTab(a)
        #expect(tabs.panes == [third, second])
        tabs.select(second)
        #expect(tabs.panes == [third, second] && tabs.activeID == second)
        tabs.close(second)
        #expect(tabs.panes == [third] && tabs.activeID == third)
        // Without a link, the next tab moves in.
        tabs.openBeside()
        #expect(tabs.tabs.count == 2)
        #expect(tabs.isSplit)
        tabs.closeSplit()
        #expect(tabs.panes == [third])
        #expect(tabs.tabs.count == 2)
    }

    @Test("Two or more tabs come back after a relaunch, and a single one starts at home")
    func restores() throws {
        let name = "BrowserTabsTests." + UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let tabs = makeTabs(defaults)
        tabs.open(a)
        tabs.save()
        #expect(makeTabs(defaults).active.session.address == nil)
        tabs.newTab(b)
        tabs.save()
        let restored = makeTabs(defaults)
        #expect(restored.tabs.map(\.session.address) == [a, b])
        #expect(restored.active.session.address == b)
    }

    @Test("Words go to Veronica-2 and addresses go to servers", arguments: [
        ("weather in paris", true), ("phlogs", true), ("what is example.com", true),
        ("example.com", false), ("localhost", false), ("example.com/a b", false),
        ("gopher://sdf", false), ("[::1]:70", false), ("host:7070", false), ("", false),
    ])
    func typedSearch(input: String, isSearch: Bool) {
        let location = GopherLocation.typed(" \(input) ")
        #expect((location == .search(for: input)) == isSearch)
        if isSearch {
            #expect(location.request == "/v2/vs\t\(input)")
            // The address shown for the results opens them again.
            #expect(GopherLocation.typed(location.displayString) == location)
        } else {
            #expect(location == GopherLocation(input))
        }
    }
}
