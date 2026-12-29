// swift-tools-version: 6.1
import CompilerPluginSupport
import PackageDescription

let macros: [Target.Dependency] = ["SwiftCompilerPlugin", "SwiftSyntax", "SwiftSyntaxBuilder", "SwiftSyntaxMacros"]
    .map { .product(name: $0, package: "swift-syntax") }
let ui: [SwiftSetting] = [.swiftLanguageMode(.v5)]

let package = Package(
    name: "swift-omnikit",
    products: [
        .library(name: "OmniUIAdwaita", targets: ["OmniUIAdwaita"]),
        .library(name: "SwiftData", targets: ["OmniSwiftData"]),
    ],
    dependencies: [
        .package(url: "https://github.com/swiftlang/swift-syntax.git", "601.0.0"..<"602.0.0"),
    ],
    targets: [
        .macro(name: "SwiftUIMacros", dependencies: macros),
        .macro(name: "SwiftDataMacros", dependencies: macros),
        .systemLibrary(name: "CAdwaitaSystem", pkgConfig: "libadwaita-1"),
        .systemLibrary(name: "CWebKitGTK", pkgConfig: "webkitgtk-6.0"),
        .target(name: "CAdwaita", dependencies: ["CAdwaitaSystem", "CWebKitGTK"],
                linkerSettings: [.linkedLibrary("dl"), .linkedLibrary("cairo")]),
        .target(name: "UniformTypeIdentifiers"),
        .target(name: "Security"),
        .target(name: "AppKit", dependencies: ["OmniUICore"]),
        .target(name: "Combine", dependencies: ["OmniUICore"]),
        .target(name: "OmniFoundationExtras"),
        .target(name: "OmniSwiftData", dependencies: ["OmniUICore", "SwiftDataMacros"], path: "Sources/SwiftData"),
        .target(name: "OmniUICore", dependencies: ["UniformTypeIdentifiers", "SwiftUIMacros"], swiftSettings: ui),
        .target(name: "OmniWebKit", dependencies: ["OmniUICore", "CAdwaita"], swiftSettings: ui),
        .target(name: "OmniUIAdwaitaRenderer", dependencies: ["OmniUICore", "CAdwaita"], swiftSettings: ui),
        .target(name: "OmniUIAdwaita", dependencies: [
            "OmniUICore", "OmniUIAdwaitaRenderer", "OmniWebKit", "Security", "AppKit",
            "Combine", "OmniFoundationExtras", "SwiftUIMacros",
        ], swiftSettings: ui),
    ]
)
