// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "bettermouse",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(
            name: "spike-phases",
            path: "Sources/spike-phases",
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
    ]
)
