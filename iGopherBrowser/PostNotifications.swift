//
//  PostNotifications.swift
//  iGopherBrowser
//

#if !os(Linux)
import Foundation
import Observation
@preconcurrency import UserNotifications
#if os(iOS) || os(visionOS)
import BackgroundTasks
#endif

/// Tells people about new posts on the pages they follow, using notifications made on this
/// device. Nothing is sent to a server other than the Gopher servers themselves.
@MainActor
@Observable
final class PostNotifications: NSObject, UNUserNotificationCenterDelegate {
    static let shared = PostNotifications()
    nonisolated static let taskID = "com.navanchauhan.iGopherBrowser.checkFollowed"

    private static let key = "notifiesAboutPosts"
    /// The system treats this as the earliest time, and usually waits longer.
    nonisolated private static let interval: TimeInterval = 60 * 60

    private(set) var isEnabled = UserDefaults.standard.bool(forKey: PostNotifications.key)
    /// The page or post of a notification someone tapped.
    var openedURL: String?

    #if os(macOS)
    @ObservationIgnored private var scheduler: NSBackgroundActivityScheduler?
    #endif

    /// Call once while the app launches, before the system delivers a tapped notification.
    func start() {
        guard !LaunchConfiguration.isUITesting || LaunchConfiguration.notifiesAboutPosts else { return }
        UNUserNotificationCenter.current().delegate = self
        #if os(macOS)
        scheduleCheck()
        #endif
        // iOS stops the app if it asks for a check now, because SwiftUI only registers
        // `backgroundTask` later in the launch. ContentView asks when the app leaves the screen.
    }

    /// Returns false if the person has turned notifications off for this app.
    func setEnabled(_ isOn: Bool) async -> Bool {
        var isAllowed = true
        if isOn {
            isAllowed = (try? await UNUserNotificationCenter.current()
                .requestAuthorization(options: [.alert, .sound])) ?? false
        }
        isEnabled = isOn && isAllowed
        UserDefaults.standard.set(isEnabled, forKey: Self.key)
        scheduleCheck()
        return isAllowed
    }

    /// Asks the system to run a check later. iOS picks a time based on battery, network and
    /// how often the app is used. On the Mac, checks run while the app is open.
    func scheduleCheck() {
        #if os(macOS)
        scheduler?.invalidate()
        scheduler = nil
        guard isEnabled else { return }
        let scheduler = NSBackgroundActivityScheduler(identifier: Self.taskID)
        scheduler.repeats = true
        scheduler.interval = Self.interval
        scheduler.qualityOfService = .utility
        scheduler.schedule { finished in
            let finish = Finish(body: finished)
            Task { @MainActor in
                await PostNotifications.shared.check()
                finish.body(.finished)
            }
        }
        self.scheduler = scheduler
        #else
        BGTaskScheduler.shared.cancel(taskRequestWithIdentifier: Self.taskID)
        guard isEnabled, !FollowingStore.shared.pages.isEmpty else { return }
        let request = BGAppRefreshTaskRequest(identifier: Self.taskID)
        request.earliestBeginDate = Date(timeIntervalSinceNow: Self.interval)
        do {
            try BGTaskScheduler.shared.submit(request)
        } catch {
            // Background App Refresh is off for this app, or this is a simulator.
            NSLog("Could not schedule a check for new posts: %@", error.localizedDescription)
        }
        #endif
    }

    /// Runs in the background: checks every followed page and announces what is new.
    func check() async {
        #if !os(macOS)
        // The system runs each request once, so ask for the next one first.
        scheduleCheck()
        #endif
        guard isEnabled else { return }
        for (page, posts) in await FollowingStore.shared.check(olderThan: 10 * 60) {
            try? await UNUserNotificationCenter.current().add(Self.request(for: page, posts: posts))
        }
    }

    static func request(for page: FollowedPage, posts: [FollowedPage.Post]) -> UNNotificationRequest {
        let content = UNMutableNotificationContent()
        content.title = page.title
        content.body = posts.count == 1 ? posts[0].title
            : "\(posts.count) new posts: " + posts.prefix(3).map(\.title).joined(separator: ", ")
        content.sound = .default
        content.threadIdentifier = page.id
        content.userInfo = ["url": posts.count == 1 ? posts[0].url : page.location.gopherURL.absoluteString]
        return UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil)
    }

    // These have to stay on the main actor. UIKit stops the app if they return on another thread.
    func userNotificationCenter(
        _ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse
    ) async {
        openedURL = response.notification.request.content.userInfo["url"] as? String
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter, willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions { [.banner, .list] }
}

#if os(macOS)
private struct Finish: @unchecked Sendable {
    let body: NSBackgroundActivityScheduler.CompletionHandler
}
#endif
#endif
