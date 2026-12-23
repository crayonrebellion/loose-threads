// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "LooseThreads",
    platforms: [.macOS(.v14)],
    targets: [
        .target(name: "LooseThreadsCore"),
        .executableTarget(name: "LooseThreads", dependencies: ["LooseThreadsCore"]),
        .testTarget(name: "LooseThreadsCoreTests", dependencies: ["LooseThreadsCore"]),
    ]
)
