// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "ClaudePanel",
    platforms: [.macOS(.v15)],
    dependencies: [
        .package(url: "https://github.com/migueldeicaza/SwiftTerm", exact: "1.99.3"),
    ],
    targets: [
        .target(name: "ClaudePanelCore"),
        .executableTarget(
            name: "ClaudePanel",
            dependencies: ["ClaudePanelCore", .product(name: "SwiftTerm", package: "SwiftTerm")]
        ),
        .testTarget(name: "ClaudePanelCoreTests", dependencies: ["ClaudePanelCore"]),
        .testTarget(name: "ClaudePanelTests", dependencies: ["ClaudePanel", "ClaudePanelCore"]),
    ]
)
