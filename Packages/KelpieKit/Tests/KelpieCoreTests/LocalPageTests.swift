import Foundation
import KelpieCore
import Testing

/// A browser tab may show a file only from the folder of its space, so a page can never reach the rest of the disk.
struct LocalPageTests {
    @Test(arguments: ["file:///r/index.html", "file:///r/docs/a%20b.svg", "file:///r/docs/../index.html#top"])
    func aFileInsideTheFolderIsAPage(url: String) throws {
        let address = try #require(URL(string: url))
        let page = try #require(LocalPage(url: address, folder: "/r"))

        #expect(page.folder == "/r")
    }

    @Test(arguments: [
        "file:///etc/hosts", "file:///r/../etc/hosts", "file:///rx/index.html", "file://evil.example/r/index.html",
        "https://example.com/r/index.html", "about:blank",
    ])
    func anyOtherAddressIsNotAPage(url: String) throws {
        #expect(try LocalPage(url: #require(URL(string: url)), folder: "/r") == nil)
    }

    @Test func aPathBecomesTheFileURLThatLoads() throws {
        let page = try #require(LocalPage(file: "/r/a b.html", in: "/r"))

        #expect(page.url.absoluteString == "file:///r/a%20b.html")
        #expect(LocalPage(file: "/etc/hosts", in: "/r") == nil)
    }
}
