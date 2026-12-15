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
        .library(name: "Bridgekit", targets: ["Bridgekit"]),
        // Stripe's payment sheet and Connect onboarding, apart so that only
        // apps that take payments link Stripe's SDK (docs/components/stripe-payment.md).
        .library(name: "BridgekitStripe", targets: ["BridgekitStripe"])
    ],
    dependencies: [
        .package(url: "https://github.com/hotwired/hotwire-native-ios", from: "1.3.1"),
        .package(url: "https://github.com/stripe/stripe-ios-spm", from: "27.1.0")
    ],
    targets: [
        .target(
            name: "Bridgekit",
            dependencies: [.product(name: "HotwireNative", package: "hotwire-native-ios")],
            path: "ios/Sources/Bridgekit",
            resources: [.process("Resources")]
        ),
        .target(
            name: "BridgekitStripe",
            dependencies: [
                "Bridgekit",
                .product(name: "HotwireNative", package: "hotwire-native-ios"),
                .product(name: "StripePaymentSheet", package: "stripe-ios-spm"),
                .product(name: "StripeConnect", package: "stripe-ios-spm")
            ],
            path: "ios/Sources/BridgekitStripe"
        ),
        .testTarget(
            name: "BridgekitStripeTests",
            dependencies: ["BridgekitStripe"],
            path: "ios/Tests/BridgekitStripeTests"
        ),
        .testTarget(
            name: "BridgekitTests",
            dependencies: ["Bridgekit"],
            path: "ios/Tests/BridgekitTests",
            resources: [.process("Resources")]
        )
    ]
)
