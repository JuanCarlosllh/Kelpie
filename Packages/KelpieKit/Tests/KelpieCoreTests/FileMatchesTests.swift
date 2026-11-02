import KelpieCore
import Testing

/// The filter must find a file by any part of its name as typed, or the user concludes it does not exist.
struct FileMatchesTests {
    private static let listing = [
        ListedFile(path: "src/SetAsDefault.tsx", isIgnored: false),
        ListedFile(path: "graphql/markAsDefault.graphql", isIgnored: false),
        ListedFile(path: "asd-x/readme.md", isIgnored: false),
        ListedFile(path: "docs/Ärger.md", isIgnored: false),
        ListedFile(path: ".github/asd.yml", isIgnored: false),
        ListedFile(path: "build/asd.o", isIgnored: true),
        ListedFile(path: "src/other.swift", isIgnored: false),
    ]

    struct Case: Sendable, CustomTestStringConvertible {
        let query: String
        let visibility: FileVisibility
        let found: [String]
        var testDescription: String { "\(query) \(visibility)" }
    }

    @Test(arguments: [
        Case(query: "asd", visibility: FileVisibility(), found: [".github/asd.yml", "graphql/markAsDefault.graphql", "src/SetAsDefault.tsx"]),
        Case(query: "ASD", visibility: FileVisibility(), found: [".github/asd.yml", "graphql/markAsDefault.graphql", "src/SetAsDefault.tsx"]),
        Case(query: "arg", visibility: FileVisibility(), found: ["docs/Ärger.md"]),
        Case(query: "src/set", visibility: FileVisibility(), found: ["src/SetAsDefault.tsx"]),
        Case(
            query: "asd",
            visibility: FileVisibility(showsHidden: false, showsIgnored: false),
            found: ["graphql/markAsDefault.graphql", "src/SetAsDefault.tsx"],
        ),
        Case(query: "asd", visibility: FileVisibility(showsHidden: true, showsIgnored: true), found: [
            ".github/asd.yml", "build/asd.o", "graphql/markAsDefault.graphql", "src/SetAsDefault.tsx",
        ]),
        Case(query: "zzz", visibility: FileVisibility(), found: []),
    ])
    func aQueryFindsFilesByNameOrByPathWithASlash(_ test: Case) {
        let matches = FileMatches.find(test.query, in: Self.listing, visibility: test.visibility, limit: 100)

        #expect(matches.files.map(\.path) == test.found)
        #expect(matches.total == test.found.count)
    }

    @Test func theLimitKeepsPathOrderAndTheTotal() {
        let matches = FileMatches.find("asd", in: Self.listing, visibility: FileVisibility(), limit: 1)

        #expect(matches.files.map(\.path) == [".github/asd.yml"])
        #expect(matches.total == 3)
    }

    @Test func aHiddenFolderHidesTheFilesInsideIt() {
        let listing = [ListedFile(path: ".config/settings.json", isIgnored: false)]

        #expect(FileMatches.find("settings", in: listing, visibility: FileVisibility(showsHidden: false, showsIgnored: false), limit: 9).total == 0)
    }
}
