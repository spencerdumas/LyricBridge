// swift-tools-version: 6.0

import PackageDescription

let package = Package(
    name: "LyricBridge",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "LyricBridge", targets: ["LyricBridge"])
    ],
    targets: [
        .executableTarget(
            name: "LyricBridge",
            path: "Sources/LyricBridge"
        )
    ],
    swiftLanguageModes: [.v5]
)
