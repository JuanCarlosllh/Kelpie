import AppKit
import KelpieCore
import KelpieStore
@testable import KelpieUI
import Testing

/// Agents rewrite plans while the user reads them, so the reader must follow the file on disk and say when it cannot.
@MainActor
struct MarkdownContentTests {
    private let folder: String
    private let path: String

    init() throws {
        let temporary = try FileManager.default.url(
            for: .itemReplacementDirectory, in: .userDomainMask, appropriateFor: URL(fileURLWithPath: NSTemporaryDirectory()), create: true,
        )
        folder = try #require(Folder.realPath(temporary.path))
        path = folder + "/guide.md"
        try write("# Guide\n\nFirst version.\n")
    }

    private func write(_ text: String) throws {
        try Data(text.utf8).write(to: URL(filePath: path))
    }

    private func open(_ widths: MarkdownWidths = MarkdownWidths(.medium)) throws -> MarkdownContent {
        try #require(MarkdownKind(watcher: FolderEvents(), widths: widths).open(path) {} as? MarkdownContent)
    }

    /// FSEvents reports within its latency, and the reader waits a moment more for the writes to settle.
    private func eventually(_ condition: () -> Bool) async -> Bool {
        for _ in 0 ..< 100 where !condition() {
            try? await Task.sleep(for: .milliseconds(20))
        }
        return condition()
    }

    @Test func theTitleIsTheFileNameAndTheTextIsTheSource() throws {
        let content = try open()
        defer { content.end() }

        #expect(content.look == TabLook(title: "guide.md"))
        #expect(try content.text() == "# Guide\n\nFirst version.\n")
    }

    @Test func aWriteRendersTheNewText() async throws {
        let content = try open()
        defer { content.end() }
        #expect(await eventually { content.topHeading == "guide" })

        try write("# Renamed\n\nSee [GitHub](https://github.com).\n")

        #expect(await eventually { content.links.map(\.absoluteString) == ["https://github.com"] })
        #expect(try content.text() == "# Renamed\n\nSee [GitHub](https://github.com).\n")
        #expect(content.note == nil)
    }

    @Test func textThatIsNoLongerUTF8KeepsTheRenderAndSaysWhy() async throws {
        let content = try open()
        defer { content.end() }
        #expect(await eventually { content.topHeading == "guide" })

        try Data([0x23, 0x20, 0xFF, 0xFE, 0x0A]).write(to: URL(filePath: path))

        #expect(await eventually { content.note == "Not current: the file is not UTF-8 text." })
        #expect(try content.text() == "# Guide\n\nFirst version.\n")
        #expect(content.canEdit)
    }

    @Test func aDeletedFileKeepsTheRenderSaysSoAndCannotBeEdited() async throws {
        let content = try open()
        defer { content.end() }
        #expect(await eventually { content.topHeading == "guide" })

        try FileManager.default.removeItem(atPath: path)

        #expect(await eventually { content.note == "The file was deleted." })
        #expect(!content.canEdit)
        #expect(try content.text() == "# Guide\n\nFirst version.\n")
    }

    /// Editors and agents often save by writing a new file and renaming it over the old one.
    @Test func aFileRenamedIntoPlaceReloads() async throws {
        let content = try open()
        defer { content.end() }
        #expect(await eventually { content.topHeading == "guide" })
        let next = folder + "/.guide.md.tmp"
        try Data("# Second\n".utf8).write(to: URL(filePath: next))

        #expect(rename(next, path) == 0)

        #expect(await eventually { (try? content.text()) == "# Second\n" })
        #expect(content.note == nil)
        #expect(content.canEdit)
    }

    /// The width is one setting for all readers, so the menu of one reader changes the setting and not only its own column.
    @Test func aReaderTakesTheWidthSettingFollowsItAndItsMenuChangesIt() throws {
        let widths = MarkdownWidths(.wide)
        let content = try open(widths)
        defer { content.end() }
        var ran: [(CommandDescriptor, [String: String])] = []
        content.attach(as: TabID(rawValue: 7)) { ran.append(($0, $1)) }

        #expect(content.width == .wide)
        widths.apply(.full)
        #expect(content.width == .full)

        content.choose(.narrow)
        #expect(ran.map(\.0) == [.setSetting])
        #expect(ran.map(\.1) == [["key": "markdown.width", "value": "narrow"]])
    }

    @Test func anEmptyFileSaysSo() async throws {
        try write("")
        let content = try open()
        defer { content.end() }

        #expect(await eventually { content.note == "This file is empty." })
    }

    @Test func anEndedReaderNoLongerFollowsTheFile() async throws {
        let content = try open()
        #expect(await eventually { content.topHeading == "guide" })

        content.end()
        try write("# Later\n")
        try await Task.sleep(for: .milliseconds(600))

        #expect(try content.text() == "# Guide\n\nFirst version.\n")
    }

    @Test func aMissingFileDoesNotExistAndABinaryOneDoesNotOpen() throws {
        let kind = MarkdownKind(watcher: FolderEvents(), widths: MarkdownWidths(.medium))
        try (Data("PNG".utf8) + Data([0])).write(to: URL(filePath: path))

        #expect(!kind.exists(folder + "/missing.md"))
        #expect(throws: (any Error).self) { try kind.open(path) {} }
    }
}
