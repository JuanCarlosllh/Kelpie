import AppKit
import KelpieCore
import KelpieEditor
@testable import KelpieUI
import Testing

/// The tab strip and `state` read the edited mark from the look, so it must follow every edit and every save.
@MainActor
struct FileContentTests {
    private let path: String

    init() throws {
        let folder = try FileManager.default.url(
            for: .itemReplacementDirectory, in: .userDomainMask, appropriateFor: URL(fileURLWithPath: NSTemporaryDirectory()), create: true,
        )
        path = folder.path + "/notes.md"
        try Data("# Notes\n".utf8).write(to: URL(filePath: path))
    }

    @Test func theTitleIsTheFileNameAndAFreshTabIsNotEdited() throws {
        let content = try FileKind().open(path) {}

        #expect(content.look == TabLook(title: "notes.md"))
    }

    @Test func anEditShowsTheDotAndASaveWritesTheBufferAndClearsIt() throws {
        var changes = 0
        let content = try FileKind().open(path) { changes += 1 }
        let textView = try #require(content.focusTarget as? NSTextView)

        textView.insertText("x", replacementRange: NSRange(location: 0, length: 0))

        #expect(content.look.isEdited)
        #expect(try content.text() == "x# Notes\n")

        try #require(content as? FileContent).save()

        #expect(!content.look.isEdited)
        #expect(try String(contentsOfFile: path, encoding: .utf8) == "x# Notes\n")
        #expect(changes == 2)
    }

    @Test func aFileThatIsNotTextDoesNotOpen() throws {
        try (Data("PNG".utf8) + Data([0])).write(to: URL(filePath: path))

        #expect(throws: (any Error).self) { try FileKind().open(path) {} }
    }

    @Test func aStyleReachesTheEditorOfTheTab() throws {
        let content = try FileKind().open(path) {}
        var settings = EditorSettings()
        settings.fontSize = 20

        content.apply(EditorStyle(settings: settings))

        #expect(try #require(content.focusTarget as? NSTextView).font?.pointSize == 20)
    }
}
