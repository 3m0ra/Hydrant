// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "HydrantCore",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "HydrantCore", targets: ["HydrantCore"]),
        .executable(name: "hydrant-bench", targets: ["hydrant-bench"]),
    ],
    targets: [
        .target(name: "HydrantCore"),
        .executableTarget(name: "hydrant-bench", dependencies: ["HydrantCore"]),
        .testTarget(name: "HydrantCoreTests", dependencies: ["HydrantCore"]),
    ]
)
