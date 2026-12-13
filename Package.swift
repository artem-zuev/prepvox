// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "Prepvox",
    platforms: [.macOS(.v26)],
    targets: [
        .target(name: "PrepvoxCore"),
        .executableTarget(name: "Prepvox", dependencies: ["PrepvoxCore"]),
        .testTarget(name: "PrepvoxCoreTests", dependencies: ["PrepvoxCore"]),
    ]
)
