//
//  FollowingView.swift
//  iGopherBrowser
//

#if !os(Linux)
import SwiftUI

/// Turns notifications about new posts on and off.
struct PostNotificationsToggle: View {
    @State private var notifications = PostNotifications.shared
    @State private var isDenied = false
    @Environment(\.openURL) private var openURL

    var body: some View {
        Toggle("Notify About New Posts", isOn: Binding(
            get: { notifications.isEnabled },
            set: { isOn in Task { isDenied = await !notifications.setEnabled(isOn) } }
        ))
        .accessibilityIdentifier("post-notifications-toggle")
        .alert("Notifications Are Off", isPresented: $isDenied) {
            Button("Open Settings") { openURL(Self.systemSettings) }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Allow notifications for iGopherBrowser in Settings, then turn this on again.")
        }
    }

    static let explanation = {
        #if os(macOS)
        "Checks the pages you follow about once an hour while iGopherBrowser is open."
        #else
        "Checks the pages you follow in the background. The system decides when, depending on battery, network and how often you use the app."
        #endif
    }()

    private static var systemSettings: URL {
        #if os(macOS)
        URL(string: "x-apple.systempreferences:com.apple.Notifications-Settings.extension")!
        #else
        URL(string: UIApplication.openNotificationSettingsURLString)!
        #endif
    }
}

struct CheckFollowedButton: View {
    @State private var following = FollowingStore.shared

    var body: some View {
        if following.isChecking {
            ProgressView().accessibilityLabel("Checking for new posts")
        } else {
            Button("Check Now", systemImage: "arrow.clockwise") { Task { await following.check() } }
                .disabled(following.pages.isEmpty)
                .accessibilityIdentifier("check-followed-button")
        }
    }
}

/// The followed pages, each with its new posts below it.
struct FollowedPagesRows: View {
    @State private var following = FollowingStore.shared
    let onOpen: (GopherLocation) -> Void
    @Environment(\.openURL) private var openURL

    var body: some View {
        ForEach(following.pages) { page in
            Button { onOpen(page.location) } label: {
                HStack {
                    Label {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(page.title)
                                .foregroundStyle(.primary)
                                .lineLimit(2)
                            if let problem = page.problem {
                                Text(problem)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(2)
                            }
                        }
                    } icon: {
                        Image(systemName: "dot.radiowaves.up.forward")
                    }
                    Spacer(minLength: 8)
                    if !page.newPosts.isEmpty {
                        Text(page.newPosts.count, format: .number)
                            .font(.caption.bold())
                            .monospacedDigit()
                            .foregroundStyle(.tint)
                            .accessibilityLabel("\(page.newPosts.count) new")
                    }
                }
                .contentShape(Rectangle())
            }
            .accessibilityIdentifier("followed-page-row")
            .contextMenu {
                if !page.newPosts.isEmpty {
                    Button("Mark as Read", systemImage: "checkmark") { following.markRead(page.location) }
                }
                Button("Stop Following", systemImage: "minus.circle", role: .destructive) {
                    following.unfollow(page.location)
                }
            }
            #if os(iOS)
            .swipeActions {
                Button("Stop Following", role: .destructive) { following.unfollow(page.location) }
            }
            #endif

            ForEach(page.newPosts.prefix(5)) { post in
                Button { open(post) } label: {
                    Text(post.title)
                        .font(.callout)
                        .foregroundStyle(.primary)
                        .lineLimit(2)
                        .padding(.leading, 32)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .contentShape(Rectangle())
                }
                .accessibilityIdentifier("new-post-row")
            }
        }
    }

    private func open(_ post: FollowedPage.Post) {
        following.markRead(url: post.url)
        if post.url.hasPrefix("gopher:") {
            onOpen(GopherLocation(post.url))
        } else if let url = URL(string: post.url) {
            openURL(url)
        }
    }
}

/// The Following section of the library sheet.
struct FollowingList: View {
    @State private var following = FollowingStore.shared
    let onOpen: (GopherLocation) -> Void

    var body: some View {
        if following.pages.isEmpty {
            ContentUnavailableView(
                "Not Following Any Pages",
                systemImage: "dot.radiowaves.up.forward",
                description: Text("Open a phlog or feed, then choose More > Follow This Page to see new posts here.")
            )
        } else {
            List {
                Section {
                    PostNotificationsToggle()
                } footer: {
                    Text(PostNotificationsToggle.explanation)
                }
                Section { FollowedPagesRows(onOpen: onOpen) }
            }
            .buttonStyle(.plain)
            .refreshable { await following.check() }
        }
    }
}

/// The Offline section of the library sheet.
struct KeptPagesList: View {
    @State private var store = PageStore.shared
    let onOpen: (GopherLocation) -> Void

    var body: some View {
        if store.kept.isEmpty {
            ContentUnavailableView(
                "No Offline Pages",
                systemImage: "arrow.down.circle",
                description: Text("Choose More > Keep Offline to read a page or file without a connection.")
            )
        } else {
            List {
                ForEach(store.kept) { page in
                    Button { onOpen(page.location) } label: {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(page.title)
                                .fontWeight(.medium)
                                .lineLimit(1)
                            Text("Saved \(page.savedAt.formatted(date: .abbreviated, time: .shortened))")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        .padding(.vertical, 2)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("kept-page-row")
                }
                .onDelete { rows in
                    for page in rows.map({ store.kept[$0] }) { store.removeKept(page.location) }
                }
            }
            .listStyle(.plain)
        }
    }
}
#endif
