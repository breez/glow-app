// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "CapacitorNativeVault",
    platforms: [.iOS(.v16)],
    products: [
        .library(name: "CapacitorNativeVault", targets: ["CapacitorNativeVault"])
    ],
    dependencies: [
        .package(name: "capacitor-ios", path: "../../ios/App/CapApp-SPM/symlinks/capacitor-ios"),
    ],
    targets: [
        .target(
            name: "CapacitorNativeVault",
            dependencies: [
                .product(name: "Capacitor", package: "capacitor-ios"),
            ],
            path: "ios/Sources/CapacitorNativeVault"
        ),
    ]
)
