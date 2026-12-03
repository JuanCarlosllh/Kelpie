// swift-tools-version: 6.2
import PackageDescription

let grammars: [(package: String, url: String, version: Version, product: String)] = [
    ("tree-sitter-swift", "https://github.com/alex-pinkus/tree-sitter-swift", "0.7.4-with-generated-files", "TreeSitterSwift"),
    ("tree-sitter-typescript", "https://github.com/tree-sitter/tree-sitter-typescript", "0.23.2", "TreeSitterTypeScript"),
    ("tree-sitter-go", "https://github.com/tree-sitter/tree-sitter-go", "0.25.0", "TreeSitterGo"),
    ("tree-sitter-json", "https://github.com/tree-sitter/tree-sitter-json", "0.24.8", "TreeSitterJSON"),
    ("tree-sitter-bash", "https://github.com/tree-sitter/tree-sitter-bash", "0.25.1", "TreeSitterBash"),
    ("tree-sitter-markdown", "https://github.com/tree-sitter-grammars/tree-sitter-markdown", "0.5.4", "TreeSitterMarkdown"),
    ("tree-sitter-rust", "https://github.com/tree-sitter/tree-sitter-rust", "0.24.2", "TreeSitterRust"),
    ("tree-sitter-java", "https://github.com/tree-sitter/tree-sitter-java", "0.23.5", "TreeSitterJava"),
    ("tree-sitter-hcl", "https://github.com/tree-sitter-grammars/tree-sitter-hcl", "1.2.0", "TreeSitterHCL"),
    ("tree-sitter-toml", "https://github.com/tree-sitter-grammars/tree-sitter-toml", "0.7.0", "TreeSitterTOML"),
    ("tree-sitter-dockerfile", "https://github.com/camdencheek/tree-sitter-dockerfile", "0.2.0", "TreeSitterDockerfile"),
    ("tree-sitter-make", "https://github.com/tree-sitter-grammars/tree-sitter-make", "1.1.1", "TreeSitterMake"),
    ("tree-sitter-go-mod", "https://github.com/camdencheek/tree-sitter-go-mod", "1.1.0", "TreeSitterGoMod"),
    ("tree-sitter-go-sum", "https://github.com/tree-sitter-grammars/tree-sitter-go-sum", "1.0.0", "TreeSitterGosum"),
    ("tree-sitter-html", "https://github.com/tree-sitter/tree-sitter-html", "0.23.2", "TreeSitterHTML"),
    ("tree-sitter-xml", "https://github.com/tree-sitter-grammars/tree-sitter-xml", "0.7.0", "TreeSitterXML"),
    ("tree-sitter-proto", "https://github.com/coder3101/tree-sitter-proto", "0.6.0", "TreeSitterProto"),
    ("tree-sitter-c-sharp", "https://github.com/tree-sitter/tree-sitter-c-sharp", "0.23.5", "TreeSitterCSharp"),
]

/// Their manifests find scanner.c relative to the working directory, which SwiftPM does not set to the package, so they are vendored.
let vendoredGrammars: [(target: String, folder: String)] = [
    ("TreeSitterJavaScript", "javascript"),
    ("TreeSitterPython", "python"),
    ("TreeSitterYAML", "yaml"),
    ("TreeSitterSQL", "sql"),
    ("TreeSitterCSS", "css"),
    ("TreeSitterSCSS", "scss"),
    ("TreeSitterGraphQL", "graphql"),
    ("TreeSitterGoTemplate", "gotmpl"),
]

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
        .library(name: "KelpieJira", targets: ["KelpieJira"]),
        .library(name: "KelpieUsage", targets: ["KelpieUsage"]),
        .library(name: "KelpieSession", targets: ["KelpieSession"]),
        .library(name: "KelpieAgents", targets: ["KelpieAgents"]),
        .library(name: "KelpieEditor", targets: ["KelpieEditor"]),
        .library(name: "KelpieThemes", targets: ["KelpieThemes"]),
        .library(name: "KelpieUpdate", targets: ["KelpieUpdate"]),
        .executable(name: "kelpie", targets: ["KelpieCLI"]),
        .executable(name: "kelpie-session", targets: ["KelpieSessionCLI"]),
    ],
    dependencies: [
        .package(url: "https://github.com/apple/swift-argument-parser", exact: "1.8.2"),
        .package(url: "https://github.com/tree-sitter/swift-tree-sitter", exact: "0.10.0"),
    ] + grammars.map { .package(url: $0.url, exact: $0.version) },
    targets: [
        .target(name: "KelpieCore"),
        .target(name: "KelpieControl", dependencies: ["KelpieCore"]),
        .target(name: "KelpieStore", dependencies: ["KelpieCore"]),
        .target(name: "KelpieGit", dependencies: ["KelpieCore"]),
        .target(name: "KelpieJira", dependencies: ["KelpieCore"]),
        .target(name: "KelpieUsage", dependencies: ["KelpieCore"]),
        .target(name: "KelpieThemes", dependencies: ["KelpieCore"], resources: [.copy("Resources/themes")]),
        .target(name: "KelpiePTY"),
        .target(name: "KelpieSession", dependencies: ["KelpieCore"]),
        .target(name: "KelpieAgents", dependencies: ["KelpieCore"]),
        .target(name: "KelpieUpdate", dependencies: ["KelpieCore"]),
        .target(name: "KelpieSessionHost", dependencies: ["KelpieCore", "KelpieSession", "KelpiePTY", "GhosttyVt"]),
        .executableTarget(name: "KelpieSessionCLI", dependencies: ["KelpieCore", "KelpieSession", "KelpieSessionHost", "KelpieAgents"]),
        .target(
            name: "KelpieUI", dependencies: ["KelpieCore", "KelpieTerminal", "KelpieEditor", "KelpieThemes"], resources: [.copy("Resources/app-icons")],
        ),
        .target(
            name: "KelpieEditor",
            dependencies: ["KelpieCore", "KelpieThemes", .product(name: "SwiftTreeSitter", package: "swift-tree-sitter")]
                + grammars.map { .product(name: $0.product, package: $0.package) }
                + vendoredGrammars.map { .target(name: $0.target) },
            resources: [.copy("Resources/queries")],
        ),
        .binaryTarget(name: "GhosttyKit", path: "Frameworks/GhosttyKit.xcframework"),
        .binaryTarget(name: "GhosttyVt", path: "Frameworks/GhosttyVt.xcframework"),
        .target(
            name: "KelpieTerminal",
            dependencies: ["KelpieCore", "GhosttyKit"],
            resources: [.copy("Resources/kelpie.ghostty"), .copy("Resources/themes")],
            linkerSettings: ["Carbon", "CoreVideo", "IOSurface", "Metal", "QuartzCore"].map { .linkedFramework($0) } + [.linkedLibrary("c++")],
        ),
        .executableTarget(name: "KelpieCLI", dependencies: [
            "KelpieControl",
            "KelpieUpdate",
            .product(name: "ArgumentParser", package: "swift-argument-parser"),
        ]),
    ] + vendoredGrammars.map { grammar in
        .target(
            name: grammar.target,
            path: "Grammars/\(grammar.folder)",
            exclude: ["LICENSE"],
            sources: ["src"],
            cSettings: [.headerSearchPath("src"), .unsafeFlags(["-w"])],
        )
    } + [
        .testTarget(name: "KelpieCoreTests", dependencies: ["KelpieCore"]),
        .testTarget(name: "KelpieControlTests", dependencies: ["KelpieControl"]),
        .testTarget(name: "KelpieCLITests", dependencies: ["KelpieCLI", "KelpieUpdate"]),
        .testTarget(name: "KelpieTerminalTests", dependencies: ["KelpieTerminal", "GhosttyKit"]),
        .testTarget(name: "KelpieStoreTests", dependencies: ["KelpieStore", "KelpieCore"]),
        .testTarget(name: "KelpieGitTests", dependencies: ["KelpieGit", "KelpieCore"]),
        .testTarget(name: "KelpieThemesTests", dependencies: ["KelpieThemes", "KelpieCore", "KelpieEditor"]),
        .testTarget(name: "KelpieUsageTests", dependencies: ["KelpieUsage", "KelpieCore"]),
        .testTarget(name: "KelpieJiraTests", dependencies: ["KelpieJira", "KelpieCore", "KelpieEditor"]),
        .testTarget(name: "KelpieSessionTests", dependencies: ["KelpieSession", "KelpiePTY", "KelpieCore", "KelpieSessionCLI"]),
        .testTarget(name: "KelpieSessionHostTests", dependencies: ["KelpieSessionHost"]),
        .testTarget(name: "KelpieUITests", dependencies: ["KelpieUI", "KelpieCore", "KelpieEditor", "KelpieStore", "KelpieTerminal", "KelpieGit"]),
        .testTarget(name: "KelpieAgentsTests", dependencies: ["KelpieAgents", "KelpieCore"]),
        .testTarget(name: "KelpieUpdateTests", dependencies: ["KelpieUpdate", "KelpieCore"]),
        .testTarget(name: "KelpieEditorTests", dependencies: ["KelpieEditor", .product(name: "SwiftTreeSitter", package: "swift-tree-sitter")]),
    ],
)
