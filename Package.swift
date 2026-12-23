// swift-tools-version: 5.10
import PackageDescription

// This package is for tests and for the snapshot tool.
// XcodeGen and project.yml make the app that players get.
let package = Package(
    name: "LooseThreads",
    platforms: [.macOS(.v14)],
    targets: [
        .target(name: "LooseThreadsCore"),
        .executableTarget(name: "LooseThreads", dependencies: ["LooseThreadsCore"], swiftSettings: [.define("SNAPSHOTS")]),
        .testTarget(name: "LooseThreadsCoreTests", dependencies: ["LooseThreadsCore"]),
    ]
)
