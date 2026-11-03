import Foundation
@testable import KelpieCore
import Testing

/// A click in the reader must never launch an app, and links written for GitHub must reach the same file or heading.
struct MarkdownLinkTests {
    private let root: String
    private let guide: String

    init() throws {
        let temporary = try FileManager.default.url(
            for: .itemReplacementDirectory, in: .userDomainMask, appropriateFor: URL(fileURLWithPath: NSTemporaryDirectory()), create: true,
        )
        root = try #require(Folder.realPath(temporary.path))
        for folder in ["/docs/sub", "/kelpie-docs"] {
            try FileManager.default.createDirectory(atPath: root + folder, withIntermediateDirectories: true)
        }
        guide = root + "/docs/guide.md"
        for file in [guide, root + "/docs/other.md", root + "/docs/img.png", root + "/kelpie-docs/a.md"] {
            FileManager.default.createFile(atPath: file, contents: Data())
        }
    }

    /// The parser resolves every link against the document, so the tests do too.
    private func action(_ link: String) throws -> MarkdownLink {
        let url = try #require(URL(string: link, relativeTo: URL(filePath: guide))).absoluteURL
        return MarkdownLink.action(for: url, in: guide, root: root)
    }

    @Test func aWebLinkOpensInTheBrowser() throws {
        #expect(try action("https://example.com/a?b=1") == .web(#require(URL(string: "https://example.com/a?b=1"))))
    }

    @Test func aFragmentOfTheSameDocumentScrollsToItsHeading() throws {
        #expect(try action("#Install-Steps") == .heading("install-steps"))
        #expect(try action("#Caf%C3%A9") == .heading("café"))
        #expect(try action("guide.md#usage") == .heading("usage"))
    }

    @Test(arguments: ["#", "#top", "guide.md"])
    func theDocumentItselfScrollsToTheTop(link: String) throws {
        #expect(try action(link) == .top)
    }

    @Test func anotherMarkdownFileOpensInAReaderAtItsHeading() throws {
        #expect(try action("other.MD#Usage") == .markdown(root + "/docs/other.MD", heading: "usage"))
        #expect(try action("../docs/other.md") == .markdown(root + "/docs/other.md", heading: nil))
    }

    @Test func aLinkFromTheRootOfTheRepositoryFindsItsFileUnderTheSpace() throws {
        #expect(try action("/kelpie-docs/a.md") == .markdown(root + "/kelpie-docs/a.md", heading: nil))
    }

    @Test func anyOtherFileOpensInTheEditor() throws {
        #expect(try action("img.png") == .file(root + "/docs/img.png"))
    }

    /// The open command then fails with its usual message, as any open of a missing file does.
    @Test func aMissingFileStillOpensSoTheCommandCanSayWhy() throws {
        #expect(try action("missing.md") == .markdown(root + "/docs/missing.md", heading: nil))
    }

    @Test(arguments: ["sub", "sub/", "mailto:a@b.com", "javascript:alert(1)", "ftp://example.com/a.md"])
    func foldersAndOtherSchemesDoNothing(link: String) throws {
        #expect(try action(link) == .nothing)
    }

    @Test(arguments: [("a.md", true), ("B.MARKDOWN", true), ("a.mdx", false), ("notes.txt", false), ("md", false)])
    func onlyMarkdownExtensionsOpenInTheReader(path: String, isMarkdown: Bool) {
        #expect(MarkdownLink.isMarkdown(path) == isMarkdown)
    }

    @Test(arguments: [("#Install", "install"), ("Usage", "usage"), ("Caf%C3%A9", "café"), ("", nil), ("#", nil)] as [(String, String?)])
    func anAnchorDropsItsHashDecodesAndLowercases(fragment: String, anchor: String?) {
        #expect(MarkdownLink.anchor(fragment) == anchor)
    }
}
