// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "KelpieKit",
    platforms: [.macOS(.v26)],
    products: [
        .library(name: "KelpieCore", targets: ["KelpieCore"]),
        .library(name: "KelpieControl", targets: ["KelpieControl"]),
        .library(name: "KelpieUI", targets: ["KelpieUI"]),
        .library(name: "KelpieTerminal", targets: ["KelpieTerminal"]),
        .library(name: "KelpieStore", targets: ["KelpieStore"]),
        .library(name: "KelpieGit", targets: ["KelpieGit"]),
        .library(name: "KelpieSession", targets: ["KelpieSession"]),
        .executable(name: "kelpie", targets: ["KelpieCLI"]),
        .executable(name: "kelpie-session", targets: ["KelpieSessionCLI"]),
    ],
    dependencies: [
        .package(url: "https://github.com/apple/swift-argument-parser", exact: "1.8.2"),
    ],
    targets: [
        .target(name: "KelpieCore"),
        .target(name: "KelpieControl", dependencies: ["KelpieCore"]),
        .target(name: "KelpieStore", dependencies: ["KelpieCore"]),
        .target(name: "KelpieGit", dependencies: ["KelpieCore"]),
        .target(name: "KelpiePTY"),
        .target(name: "KelpieSession", dependencies: ["KelpieCore"]),
        .target(name: "KelpieSessionHost", dependencies: ["KelpieCore", "KelpieSession", "KelpiePTY", "GhosttyVt"]),
        .executableTarget(name: "KelpieSessionCLI", dependencies: ["KelpieCore", "KelpieSession", "KelpieSessionHost"]),
        .target(name: "KelpieUI", dependencies: ["KelpieCore", "KelpieTerminal"]),
        .binaryTarget(name: "GhosttyKit", path: "Frameworks/GhosttyKit.xcframework"),
        .binaryTarget(name: "GhosttyVt", path: "Frameworks/GhosttyVt.xcframework"),
        .target(
            name: "KelpieTerminal",
            dependencies: ["KelpieCore", "GhosttyKit"],
            resources: [.copy("Resources/kelpie.ghostty")],
            linkerSettings: ["Carbon", "CoreVideo", "IOSurface", "Metal", "QuartzCore"].map { .linkedFramework($0) } + [.linkedLibrary("c++")],
        ),
        .executableTarget(name: "KelpieCLI", dependencies: [
            "KelpieControl",
            .product(name: "ArgumentParser", package: "swift-argument-parser"),
        ]),
        .testTarget(name: "KelpieCoreTests", dependencies: ["KelpieCore"]),
        .testTarget(name: "KelpieControlTests", dependencies: ["KelpieControl"]),
        .testTarget(name: "KelpieCLITests", dependencies: ["KelpieCLI"]),
        .testTarget(name: "KelpieTerminalTests", dependencies: ["KelpieTerminal", "GhosttyKit"]),
        .testTarget(name: "KelpieStoreTests", dependencies: ["KelpieStore", "KelpieCore"]),
        .testTarget(name: "KelpieGitTests", dependencies: ["KelpieGit", "KelpieCore"]),
        .testTarget(name: "KelpieSessionTests", dependencies: ["KelpieSession", "KelpiePTY", "KelpieCore", "KelpieSessionCLI"]),
        .testTarget(name: "KelpieSessionHostTests", dependencies: ["KelpieSessionHost"]),
        .testTarget(name: "KelpieUITests", dependencies: ["KelpieUI", "KelpieCore", "KelpieStore", "KelpieTerminal"]),
    ],
)
