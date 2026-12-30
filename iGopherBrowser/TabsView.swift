//
//  TabsView.swift
//  iGopherBrowser
//

#if !os(Linux)
import SwiftUI

extension BrowserTabs.Tab {
    @MainActor var title: String { session.files.last?.title ?? session.address?.title ?? "New Tab" }
}

/// Every open tab, in a sheet.
struct TabsView: View {
    let tabs: BrowserTabs
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                ForEach(tabs.tabs) { tab in
                    HStack {
                        Button {
                            tabs.select(tab.id)
                            dismiss()
                        } label: {
                            Label {
                                Text(tab.title)
                                    .foregroundStyle(.primary)
                                    .fontWeight(tab.id == tabs.activeID ? .semibold : .regular)
                                    .lineLimit(2)
                            } icon: {
                                Image(systemName: tab.id == tabs.activeID ? "checkmark" : "doc.plaintext")
                                    .foregroundStyle(.tint)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .contentShape(Rectangle())
                        }
                        .accessibilityIdentifier("tab-row")
                        .accessibilityAddTraits(tab.id == tabs.activeID ? .isSelected : [])
                        Button("Close Tab", systemImage: "xmark") { tabs.close(tab.id) }
                            .labelStyle(.iconOnly)
                            .foregroundStyle(.secondary)
                            .frame(width: 44, height: 44)
                            .contentShape(Rectangle())
                            .accessibilityIdentifier("close-tab-button")
                    }
                    .buttonStyle(.borderless)
                }
            }
            .listStyle(.plain)
            .navigationTitle("Tabs")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Done") { dismiss() }
                        .accessibilityIdentifier("tabs-done-button")
                }
                ToolbarItem(placement: .primaryAction) {
                    Button("New Tab", systemImage: "plus") {
                        tabs.newTab()
                        dismiss()
                    }
                    .accessibilityIdentifier("new-tab-button")
                }
            }
        }
        #if os(macOS)
        .frame(minWidth: 400, minHeight: 360)
        #endif
    }
}

/// The open tabs in a row above the page, for wide windows.
struct TabStrip: View {
    let tabs: BrowserTabs

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(tabs.tabs) { tab in
                        chip(tab).id(tab.id)
                    }
                    Button("New Tab", systemImage: "plus") { tabs.newTab() }
                        .labelStyle(.iconOnly)
                        .frame(width: 36, height: 36)
                        .contentShape(Rectangle())
                        .accessibilityIdentifier("strip-new-tab-button")
                }
                .buttonStyle(.plain)
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
            }
            .onChange(of: tabs.activeID) { withAnimation { proxy.scrollTo(tabs.activeID) } }
        }
    }

    private func chip(_ tab: BrowserTabs.Tab) -> some View {
        let isActive = tab.id == tabs.activeID
        return HStack(spacing: 0) {
            Button { tabs.select(tab.id) } label: {
                Text(tab.title)
                    .font(.subheadline)
                    .fontWeight(isActive ? .semibold : .regular)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .frame(maxWidth: 180)
                    .padding(.leading, 12)
                    .frame(minHeight: 36)
                    .contentShape(Rectangle())
            }
            .accessibilityIdentifier("tab-chip")
            .accessibilityAddTraits(isActive ? .isSelected : [])
            Button("Close Tab", systemImage: "xmark") { tabs.close(tab.id) }
                .labelStyle(.iconOnly)
                .font(.caption2.bold())
                .foregroundStyle(.secondary)
                .frame(width: 32, height: 36)
                .contentShape(Rectangle())
        }
        .background(.tint.opacity(isActive ? 0.2 : 0.06), in: .rect(cornerRadius: 10))
    }
}
#endif
