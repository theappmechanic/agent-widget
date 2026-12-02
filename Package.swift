// swift-tools-version:5.10
import PackageDescription

let package = Package(
    name: "AgentWidget",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(name: "AgentWidget", path: "Sources/AgentWidget", exclude: ["Icons"])
    ]
)
