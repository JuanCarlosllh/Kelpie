// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "KelpieKit",
    platforms: [.macOS(.v26)],
    products: [
        .library(name: "KelpieCore", targets: ["KelpieCore"]),
        .library(name: "KelpieControl", targets: ["KelpieControl"]),
        .library(name: "KelpieUI", targets: ["KelpieUI"]),
        .executable(name: "kelpie", targets: ["KelpieCLI"]),
    ],
    dependencies: [
        .package(url: "https://github.com/apple/swift-argument-parser", exact: "1.8.2"),
    ],
    targets: [
        .target(name: "KelpieCore"),
        .target(name: "KelpieControl", dependencies: ["KelpieCore"]),
        .target(name: "KelpieUI", dependencies: ["KelpieCore"]),
        .executableTarget(name: "KelpieCLI", dependencies: [
            "KelpieControl",
            .product(name: "ArgumentParser", package: "swift-argument-parser"),
        ]),
        .testTarget(name: "KelpieCoreTests", dependencies: ["KelpieCore"]),
        .testTarget(name: "KelpieControlTests", dependencies: ["KelpieControl"]),
        .testTarget(name: "KelpieCLITests", dependencies: ["KelpieCLI"]),
    ],
)
