// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "bettermouse",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "BetterMouse", targets: ["BetterMouse"]),
    ],
    targets: [
        .executableTarget(
            name: "spike-phases",
            path: "Sources/spike-phases",
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
        // Núcleo puro (Foundation apenas): Swift 6 com concorrência estrita.
        .target(name: "BetterMouseCore", path: "Sources/BetterMouseCore"),
        // Cabeçalho SPI do IOKit (usado pela Tarefa 7).
        .target(name: "BetterMouseSPI", path: "Sources/BetterMouseSystem/SPI", publicHeadersPath: "."),
        .target(
            name: "BetterMouseSystem",
            dependencies: ["BetterMouseCore", "BetterMouseSPI"],
            path: "Sources/BetterMouseSystem",
            exclude: ["SPI"],
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
        .executableTarget(
            name: "BetterMouse",
            dependencies: ["BetterMouseCore", "BetterMouseSystem"],
            path: "Sources/BetterMouse"
        ),
        .testTarget(
            name: "BetterMouseCoreTests",
            dependencies: ["BetterMouseCore"],
            path: "Tests/BetterMouseCoreTests"
        ),
        .testTarget(
            name: "BetterMouseSystemTests",
            dependencies: ["BetterMouseSystem", "BetterMouseCore"],
            path: "Tests/BetterMouseSystemTests",
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
    ]
)
