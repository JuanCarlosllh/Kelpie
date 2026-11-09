import AppKit
import KelpieCore
@testable import KelpieEditor
import Testing

/// Colours land while the user scrolls, so painting them must cost the same wherever the screen is.
@MainActor
struct ColourPaintTests {
    private static let text = (1 ... 300).map { "let value\($0) = compute(\($0), \"text\", 0x\($0)) + other.call(argument: \($0), flag: true)\n" }.joined()

    /// AppKit lays out a text view's screen on a display invalidation only while its window is visible.
    private let window: NSWindow = {
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 800, height: 300), styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        return window
    }()

    /// Lines tighter than the font let glyphs draw outside their line fragments, which makes finding the glyphs on screen slow.
    private var tight: EditorStyle {
        var settings = EditorSettings()
        settings.wrapsLines = false
        settings.lineHeight = 0.85
        return EditorStyle(settings: settings)
    }

    private func review(files: Int) throws -> [FileDiff] {
        let patch = "@@ -1,300 +1,300 @@\n" + Self.text.split(separator: "\n").map { " \($0)\n" }.joined()
        return try (0 ..< files).map { index in
            try FileDiff(
                change: FileChange(path: "\(index).swift", previousPath: nil, status: .modified, additions: 0, deletions: 0),
                body: .hunks(PatchParser.hunks(patch)),
                oldText: Self.text,
                newText: Self.text,
            )
        }
    }

    /// From the review on screen, scrolled as a mouse wheel does, until every file shows its colours.
    private func colouring(_ files: [FileDiff], scrolledTo offset: CGFloat) async -> Duration {
        let view = DiffView()
        window.contentView = view
        view.apply(tight)
        view.layoutSubtreeIfNeeded()
        let start = ContinuousClock.now
        view.show(DiffDocument(files: files, more: 0), files: files)
        view.contentView.scroll(to: NSPoint(x: 0, y: offset))
        view.reflectScrolledClipView(view.contentView)
        view.display()
        await view.coloursSettled()
        return start.duration(to: .now)
    }

    // Catches: each highlight invalidating the display on its own, so AppKit finds the glyphs on screen once per highlight.
    @Test func colouringAReviewScrolledDownCostsAboutWhatItCostsAtTheTop() async throws {
        window.orderBack(nil)
        defer { window.orderOut(nil) }
        let files = try review(files: 4)
        let top = await colouring(files, scrolledTo: 0)
        let middle = await colouring(files, scrolledTo: 8000)

        #expect(middle < top * 2, "top \(top), middle \(middle)")
    }

    /// From a scroll of a file whose colours are on screen until the lines around the new screen show theirs.
    private func recolouring(scrolledTo offset: CGFloat) async throws -> Duration {
        let folder = try FileManager.default.url(
            for: .itemReplacementDirectory, in: .userDomainMask, appropriateFor: URL(fileURLWithPath: NSTemporaryDirectory()), create: true,
        )
        defer { try? FileManager.default.removeItem(at: folder) }
        let path = folder.appending(path: "main.swift").path
        try Data(String(repeating: Self.text, count: 4).utf8).write(to: URL(filePath: path))
        let view = try EditorView(file: TextFile.read(path))
        window.contentView = view
        view.apply(tight)
        view.layoutSubtreeIfNeeded()
        view.display()
        await view.coloursSettled()
        let start = ContinuousClock.now
        view.contentView.scroll(to: NSPoint(x: 0, y: offset))
        view.reflectScrolledClipView(view.contentView)
        view.display()
        await view.coloursSettled()
        return start.duration(to: .now)
    }

    // Catches: the editor painting each highlight with its own display invalidation, so a scroll far down recolours slowly.
    @Test func recolouringAFileFarDownCostsAboutWhatItCostsOneScreenDown() async throws {
        window.orderBack(nil)
        defer { window.orderOut(nil) }
        let near = try await recolouring(scrolledTo: 300)
        let far = try await recolouring(scrolledTo: 8000)

        #expect(far < near * 2, "near \(near), far \(far)")
    }
}
