import Foundation
import KelpieCore
import Testing

/// The socket may name any path, so a command of the Files section must never reach outside the folder of the space.
struct RootedPathTests {
    @Test(arguments: [
        ("/r/src/a.swift", "/r/src/a.swift"),
        ("/r", "/r"),
        ("/r/", "/r"),
        ("/r/src/../README.md", "/r/README.md"),
        ("/r/./src", "/r/src"),
    ])
    func aPathInsideTheRootResolves(path: String, resolved: String) {
        #expect(RootedPath.resolve(path, in: "/r") == resolved)
    }

    @Test(arguments: ["/etc/hosts", "/r/../etc", "/rx/a", "/", "src/a.swift", ""])
    func aPathOutsideTheRootOrRelativeIsRefused(path: String) {
        #expect(RootedPath.resolve(path, in: "/r") == nil)
    }

    @Test func theRelativePathStartsBelowTheRoot() {
        #expect(RootedPath.relative("/r/src/a.swift", to: "/r") == "src/a.swift")
        #expect(RootedPath.relative("/r", to: "/r") == ".")
        #expect(RootedPath.relative("/etc", to: "/r") == nil)
    }
}
