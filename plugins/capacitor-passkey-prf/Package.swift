// swift-tools-version: 6.0
import PackageDescription

// Local path to the Spark SDK Swift package. Pinned to the SHA in
// glow-app's `.spark-sdk-ref`; rebuild via `make sdk-ios`.
let sdkPath = "../../../spark-sdk/crates/breez-sdk/bindings/langs/swift"

let package = Package(
    name: "CapacitorPasskeyPrf",
    platforms: [.iOS(.v16), .macOS(.v15)],
    products: [
        .library(name: "CapacitorPasskeyPrf", targets: ["CapacitorPasskeyPrf"])
    ],
    dependencies: [
        .package(name: "capacitor-ios", path: "../../ios/App/CapApp-SPM/symlinks/capacitor-ios"),
        .package(path: sdkPath),
    ],
    targets: [
        .target(
            name: "CapacitorPasskeyPrf",
            dependencies: [
                .product(name: "BreezSdkSpark", package: "swift"),
                .product(name: "Capacitor", package: "capacitor-ios"),
            ],
            path: "ios/Sources/CapacitorPasskeyPrf",
            // Capacitor's CAPPluginCall isn't Sendable, so the standard
            // `Task { call.resolve() }` bridge pattern trips Swift 6
            // strict concurrency. Pin the language mode to v5 (matching
            // the capacitor-native-vault plugin); tools 6.0 stays only
            // for the .macOS(.v15) platform API.
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
    ]
)
