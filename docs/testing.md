# Testing

iGopherBrowser has three useful verification layers:

1. Unit tests for parsing, browser session behavior, file loading, and model helpers.
2. Fixture-backed UI tests that run against a local in-process Gopher server.
3. Opt-in live UI tests for public Gopher endpoints.

## Unit Tests

```sh
xcodebuild test \
  -project iGopherBrowser.xcodeproj \
  -scheme iGopherBrowserTests \
  -destination 'platform=iOS Simulator,name=iPhone 16 Pro,OS=26.0' \
  -derivedDataPath /tmp/iGopherBrowser-unit-ios \
  COMPILER_INDEX_STORE_ENABLE=NO
```

## Fixture UI Tests

These tests avoid public network dependencies. The UI test process starts a local Gopher fixture server, launches the app with `-uiTesting`, browses fixture menus, performs a search, opens a text file, and verifies rendered content.

```sh
xcodebuild test \
  -project iGopherBrowser.xcodeproj \
  -scheme iGopherBrowserUITests \
  -destination 'platform=iOS Simulator,name=iPhone 16 Pro,OS=26.0' \
  -derivedDataPath /tmp/iGopherBrowser-ui-ios \
  -only-testing:iGopherBrowserUITests/BrowserEndToEndTests \
  COMPILER_INDEX_STORE_ENABLE=NO
```

## Live UI Tests

The legacy live-network UI test is disabled by default. Run it only when you explicitly want to verify a public Gopher endpoint:

```sh
RUN_LIVE_GOPHER_UI_TESTS=1 xcodebuild test \
  -project iGopherBrowser.xcodeproj \
  -scheme iGopherBrowserUITests \
  -destination 'platform=iOS Simulator,name=iPhone 16 Pro,OS=26.0' \
  -derivedDataPath /tmp/iGopherBrowser-ui-live \
  -only-testing:iGopherBrowserUITests/iGopherBrowserUITests/testExample \
  COMPILER_INDEX_STORE_ENABLE=NO
```

If Xcode logs `The device is passcode protected` while these commands target a simulator, that is Xcode polling a locked physical device. It is noisy but not a test failure unless the command exits nonzero.

## Linux Adwaita

The Swift package expects OmniKit at `../../GitHub-Repos/swift-omnikit` relative to this checkout. Use a Swift toolchain with SwiftPM and the Linux GTK4, libadwaita, and WebKitGTK development packages required by OmniKit. The Linux save dialog uses Python 3 with PyGObject and GTK4 introspection.

The following commands were exercised with Swift 6.3.3 on Ubuntu 26.04.

```sh
swift test
./script/build_and_run_adwaita.sh
```

To run a repeatable browser session, point the app at a running Gopher server. This example assumes a local server on port 7071. Isolate preferences from your normal browser profile.

```sh
profile="$(mktemp -d)"
HOME="$profile" XDG_CONFIG_HOME="$profile/.config" .build/debug/iGopherBrowserAdwaita \
  -uiTesting -uiTestingAutoLoadHome -uiTestHomeURL gopher://127.0.0.1:7071/
```

Check directory navigation, Back and Forward, a text file, Save As, server search, adding a bookmark, and selecting an entry in History. To check persistence, run the same executable twice with the same profile and no UI testing arguments. A normal launch saves bookmarks and history to the local preferences store. UI testing keeps the browser library in memory.
