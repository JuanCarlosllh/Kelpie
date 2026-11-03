import Foundation
@testable import KelpieCore
import Testing

/// The socket and the reader's links reach the window through these, so a bad argument fails before any tab changes.
struct MarkdownRequestsTests {
    private let home: String
    private let file: String

    init() throws {
        let temporary = try FileManager.default.url(
            for: .itemReplacementDirectory, in: .userDomainMask, appropriateFor: URL(fileURLWithPath: NSTemporaryDirectory()), create: true,
        )
        home = try #require(Folder.realPath(temporary.path))
        file = home + "/guide.md"
        FileManager.default.createFile(atPath: file, contents: Data("# Guide\n".utf8))
    }

    @Test func openTakesThePathThePaneAndANormalisedHeading() throws {
        let request = try MarkdownOpenRequest(arguments: ["path": "~/guide.md", "pane": "3", "heading": "#Install%20Steps"], home: home)

        #expect(request.file.path == file)
        #expect(request.file.pane == PaneID(rawValue: 3))
        #expect(request.heading == "install steps")
    }

    @Test func openWithoutAHeadingOpensAtTheTop() throws {
        #expect(try MarkdownOpenRequest(arguments: ["path": file], home: home).heading == nil)
    }

    @Test func openRefusesAFolderAMissingPathAndUnknownArguments() {
        for arguments in [["path": home], [:], ["path": file, "scope": "branch"], ["path": file, "pane": "0"]] {
            #expect(throws: CommandError.self) { try MarkdownOpenRequest(arguments: arguments, home: home) }
        }
    }

    @Test func followTakesATabAndALink() throws {
        let request = try MarkdownFollowRequest(arguments: ["terminal": "4", "link": "file:///docs/other.md#usage"])

        #expect(request.tab == TabID(rawValue: 4))
        #expect(request.link.absoluteString == "file:///docs/other.md#usage")
    }

    @Test func followWithoutATabUsesTheFocusedOne() throws {
        #expect(try MarkdownFollowRequest(arguments: ["link": "https://example.com"]).tab == nil)
    }

    @Test func followRefusesAMissingLinkABadTabAndUnknownArguments() {
        for arguments in [[:], ["link": ""], ["link": "https://example.com", "terminal": "0"], ["link": "https://example.com", "path": "/a"]] {
            #expect(throws: CommandError.self) { try MarkdownFollowRequest(arguments: arguments) }
        }
    }
}
