// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "KelpieKit",
    platforms: [.macOS(.v26)],
    products: [
        .library(name: "KelpieCore", targets: ["KelpieCore"]),
        .library(name: "KelpieControl", targets: ["KelpieControl"]),
    ],
    targets: [
        .target(name: "KelpieCore"),
        .target(name: "KelpieControl", dependencies: ["KelpieCore"]),
        .testTarget(name: "KelpieCoreTests", dependencies: ["KelpieCore"]),
        .testTarget(name: "KelpieControlTests", dependencies: ["KelpieControl"]),
    ]
)
