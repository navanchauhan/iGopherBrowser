//
//  Telemetry.swift
//  iGopherBrowser
//

import Foundation
import TelemetryDeck

/// The only code that sends telemetry. Events come from fixed lists and cannot carry text, so
/// addresses, search words, file names and error messages have no way in.
enum Telemetry {
    enum Event: Equatable {
        case launched, pressedGo, pressedHome, searchUnavailable, unknownFileType, savedFile
        case pageFailed(Failure)

        var name: String {
            switch self {
            case .launched: "applicationDidFinishLaunching"
            case .pressedGo: "applicationClickedGo"
            case .pressedHome: "applicationClickedHome"
            case .searchUnavailable: "applicationSearchError"
            case .unknownFileType: "applicationUnableToDetectFiletype"
            case .savedFile: "applicationSavedFile"
            case .pageFailed: "applicationRequestError"
            }
        }

        var parameters: [String: String] {
            if case .pageFailed(let failure) = self { ["reason": failure.rawValue] } else { [:] }
        }
    }

    /// Why a page failed, without the server's name or its message.
    enum Failure: String, CaseIterable {
        case invalidRequest, cannotConnect, timedOut, interrupted, tooLarge, invalidMenu, serverError, other

        init(_ error: (any Error)?) {
            self = switch error as? GopherNetworkError {
            case .invalidRequest: .invalidRequest
            case .cannotConnect: .cannotConnect
            case .timedOut: .timedOut
            case .interrupted: .interrupted
            case .tooLarge: .tooLarge
            case .invalidMenu: .invalidMenu
            case .server: .serverError
            case nil: .other
            }
        }
    }

    private static var isOn = false

    /// Starts telemetry unless the person opted out. Call again when they change their mind.
    static func start(defaults: UserDefaults = .standard) {
        let optedOut = defaults.bool(forKey: "telemetryOptOut")
        if isOn {
            TelemetryDeck.terminate()
            isOn = false
        }
        #if !os(Linux)
        guard discardUnsentEvents(optedOut: optedOut, defaults: defaults) else { return }
        #endif
        // TelemetryDeck sends events left from earlier even when told that analytics are disabled,
        // so after opting out it is not started at all.
        guard !optedOut else { return }
        TelemetryDeck.initialize(config: .init(appID: "400187ED-ADA9-4AB4-91F8-8825AD8FC67C"))
        isOn = true
    }

    static func send(_ event: Event) {
        guard isOn else { return }
        TelemetryDeck.signal(event.name, parameters: event.parameters)
    }

    #if !os(Linux)
    /// Where TelemetryDeck keeps events it could not send yet.
    static let unsentEvents = URL.cachesDirectory.appending(path: "telemetrysignalcache")

    /// Versions before 1.3 put addresses and file names in events, and some may still be waiting
    /// to be sent. They are deleted once after updating, and always after opting out.
    /// Returns false if they could not be deleted.
    @discardableResult
    static func discardUnsentEvents(optedOut: Bool, defaults: UserDefaults, file: URL = unsentEvents) -> Bool {
        let key = "discardedOldTelemetry"
        guard optedOut || !defaults.bool(forKey: key) else { return true }
        do { try FileManager.default.removeItem(at: file) } catch CocoaError.fileNoSuchFile {} catch { return false }
        defaults.set(true, forKey: key)
        return true
    }
    #endif
}
