import KelpieCore
import Testing

/// The socket hands these paths in, so nothing outside the folder of the space may get through.
struct FilePathsTests {
    @Test func aPathInsideTheRootResolvesToItself() {
        #expect(FilePaths.resolve("/src/app/Sources/main.swift", inside: "/src/app") == "/src/app/Sources/main.swift")
        #expect(FilePaths.resolve("/src/app/./Sources/../README.md", inside: "/src/app/") == "/src/app/README.md")
    }

    @Test func theRootItselfLiesInside() {
        #expect(FilePaths.resolve("/src/app", inside: "/src/app") == "/src/app")
        #expect(FilePaths.resolve("/src/app/Sources/..", inside: "/src/app") == "/src/app")
    }

    @Test(arguments: [
        "/src/app/../other/secret",
        "/src/app/..",
        "/src/apple/file",
        "/etc/passwd",
        "Sources/main.swift",
        "",
    ])
    func aPathOutsideTheRootOrRelativeIsRefused(path: String) {
        #expect(FilePaths.resolve(path, inside: "/src/app") == nil)
    }

    @Test func onlyTheOutermostPathsStayInTheirGivenOrder() {
        let paths = ["/r/src/main.swift", "/r/docs", "/r/src", "/r/docs/guide/a.md", "/r/docs-old/b.md", "/r/src"]

        #expect(FilePaths.outermost(paths) == ["/r/docs", "/r/src", "/r/docs-old/b.md"])
    }
}
