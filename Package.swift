// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "ClaudePanel",
    platforms: [.macOS(.v15)],
    targets: [
        .target(name: "ClaudePanelCore"),
        .executableTarget(name: "ClaudePanel", dependencies: ["ClaudePanelCore"]),
        .testTarget(name: "ClaudePanelCoreTests", dependencies: ["ClaudePanelCore"]),
    ]
)
