//
//  iGopherBrowserApp.swift
//  iGopherBrowser
//
//  Created by Navan Chauhan on 12/12/23.
//

import SwiftUI
import SwiftData
import AppIntents
#if canImport(UIKit)
import UIKit
#endif
import TelemetryDeck

#if os(Linux)
private final class BrowserLifecycle: NSApplicationDelegate {
    static let shared = BrowserLifecycle()

    nonisolated init() {
        _ = NotificationCenter.default.addObserver(
            forName: NSApplication.willTerminateNotification, object: nil, queue: nil
        ) { _ in
            MainActor.assumeIsolated {
                GopherNetwork.client.shutdown()
                LoadedGopherFile.removeActivePreviews()
                UserDefaults.standard.synchronize()
            }
        }
    }

    nonisolated func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        true
    }
}
#endif

@main
struct iGopherBrowserApp: App {
    var sharedModelContainer: ModelContainer = {
        let schema = Schema([Bookmark.self, HistoryItem.self])
        let isUITesting = ProcessInfo.processInfo.arguments.contains("-uiTesting")
        let modelConfiguration = ModelConfiguration(schema: schema, isStoredInMemoryOnly: isUITesting)
        do {
            let container = try ModelContainer(for: schema, configurations: [modelConfiguration])
            #if os(Linux)
            BrowserArchive.restore(into: container.mainContext)
            #endif
            return container
        } catch {
            fatalError("Could not create ModelContainer: \(error)")
        }
    }()

    var body: some Scene {
        WindowGroup {
            ContentView()
        }
        .modelContainer(sharedModelContainer)
        #if os(iOS) || os(visionOS)
        .backgroundTask(.appRefresh(PostNotifications.taskID)) {
            await PostNotifications.shared.check()
        }
        #endif
        #if os(macOS)
        .commands {
            SidebarCommands()
        }
        #endif
        #if os(macOS)
            Settings {
                SettingsView()
            }
        #endif
    }

    init() {
        #if os(Linux)
        NSApp.delegate = BrowserLifecycle.shared
        #endif
        LaunchConfiguration.apply()

        let configuration = TelemetryDeck.Config(
            appID: "400187ED-ADA9-4AB4-91F8-8825AD8FC67C")
        configuration.analyticsDisabled = UserDefaults.standard.bool(forKey: "telemetryOptOut")
        TelemetryDeck.initialize(config: configuration)

        // Default CRT experience for brand-new installs
        if UserDefaults.standard.object(forKey: "crtMode") == nil {
            UserDefaults.standard.set(true, forKey: "crtMode")
            UserDefaults.standard.set(
                CRTPhosphorColor.amber.rawValue,
                forKey: "crtPhosphorColor")
        }

#if canImport(UIKit)
        // Set default link colour if none saved yet: light mode = system blue, dark mode = white
        if UserDefaults.standard.object(forKey: "linkColour") == nil {
            let uiColor = UIColor { traits in
                traits.userInterfaceStyle == .dark ? .white : .systemBlue
            }
            let defaultColor = Color(uiColor)
            UserDefaults.standard.set(defaultColor.rawValue, forKey: "linkColour")
        }
#endif

        #if !os(Linux)
        PostNotifications.shared.start()
        #endif

        TelemetryDeck.signal("applicationDidFinishLaunching")
    }
}
