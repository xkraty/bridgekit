// swift-tools-version: 6.0
//
// The iOS half of bridgekit. It lives at the repository root because Swift
// Package Manager only finds a package there; the sources are under ios/.

import PackageDescription

let package = Package(
    name: "Bridgekit",
    // The package's own strings (confirm's default labels), English only.
    defaultLocalization: "en",
    platforms: [
        .iOS(.v15)
    ],
    products: [
        .library(name: "Bridgekit", targets: ["Bridgekit"])
    ],
    dependencies: [
        .package(url: "https://github.com/hotwired/hotwire-native-ios", from: "1.3.1")
    ],
    targets: [
        // Components copied from joemasilotti/bridge-components (MIT), kept as
        // their own module in Swift 5 mode, as written upstream. Bridgekit
        // lists them in Bridgekit.components and re-exports the module.
        .target(
            name: "Bridgework",
            dependencies: [.product(name: "HotwireNative", package: "hotwire-native-ios")],
            path: "ios/Sources/Bridgework",
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
        .target(
            name: "Bridgekit",
            dependencies: [
                "Bridgework",
                .product(name: "HotwireNative", package: "hotwire-native-ios")
            ],
            path: "ios/Sources/Bridgekit",
            resources: [.process("Resources")]
        ),
        .testTarget(
            name: "BridgekitTests",
            dependencies: ["Bridgekit"],
            path: "ios/Tests/BridgekitTests",
            resources: [.process("Resources")]
        )
    ]
)
