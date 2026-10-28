// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "KelpieKit",
    platforms: [.macOS(.v26)],
    products: [
        .library(name: "KelpieCore", targets: ["KelpieCore"]),
    ],
    targets: [
        .target(name: "KelpieCore"),
        .testTarget(name: "KelpieCoreTests", dependencies: ["KelpieCore"]),
    ]
)
