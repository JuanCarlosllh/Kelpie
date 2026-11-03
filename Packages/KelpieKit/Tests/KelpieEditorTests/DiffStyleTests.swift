import AppKit
import KelpieCore
@testable import KelpieEditor
import Testing

/// A settings change reaches open reviews, so it must keep the line the user reads and recolour without a new read.
@MainActor
struct DiffStyleTests {
    private static let lines = (1 ... 120).map { "let a\($0) = \($0)\n" }.joined()
    private static let context = (1 ... 120).map { " let a\($0) = \($0)\n" }.joined()
    private let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 600, height: 200), styleMask: [.titled], backing: .buffered, defer: false)

    private func file(_ path: String, _ patch: String, old: String?, new: String?) throws -> FileDiff {
        try FileDiff(
            change: FileChange(path: path, previousPath: nil, status: .modified, additions: 1, deletions: 1),
            body: .hunks(PatchParser.hunks(patch)),
            oldText: old,
            newText: new,
        )
    }

    private func view(_ files: [FileDiff], appearance: NSAppearance.Name = .darkAqua) -> DiffView {
        let view = DiffView()
        window.appearance = NSAppearance(named: appearance)
        view.frame = NSRect(x: 0, y: 0, width: 600, height: 200)
        window.contentView = view
        view.layoutSubtreeIfNeeded()
        view.show(DiffDocument(files: files, more: 0), files: files)
        return view
    }

    private func style(_ change: (inout EditorSettings) -> Void) -> EditorStyle {
        var settings = EditorSettings()
        change(&settings)
        return EditorStyle(settings: settings)
    }

    private func hex(_ color: NSColor?, in appearance: NSAppearance.Name) throws -> String {
        var resolved: NSColor?
        try #require(NSAppearance(named: appearance)).performAsCurrentDrawingAppearance { resolved = color?.usingColorSpace(.sRGB) }
        let rgb = try #require(resolved)
        return String(
            format: "#%02x%02x%02x",
            Int((rgb.redComponent * 255).rounded()),
            Int((rgb.greenComponent * 255).rounded()),
            Int((rgb.blueComponent * 255).rounded()),
        )
    }

    @Test func aLargerFontMakesTheFileHeaderTallerInProportion() throws {
        let files = try ["a.txt", "b.txt"].map { try file($0, "@@ -1 +1 @@\n-a\n+b\n", old: "a\n", new: "b\n") }
        let view = view(files)

        view.apply(style { $0.fontSize = 20 })

        let layout = try #require(view.textView.layoutManager)
        layout.ensureLayout(forCharacterRange: NSRange(location: 0, length: (view.textView.string as NSString).length))
        let header = layout.lineFragmentUsedRect(
            forGlyphAt: layout.glyphIndexForCharacter(at: view.document.starts[view.document.fileRows[1]]),
            effectiveRange: nil,
        )
        #expect(abs(header.height - (30.0 * 20 / 13).rounded()) <= 1)
        #expect(view.textView.font?.pointSize == 20)
    }

    @Test func aLargerFontKeepsTheTopFileAndLine() throws {
        let files = try ["a.swift", "b.swift", "c.swift"].map { try file($0, "@@ -1,120 +1,120 @@\n" + Self.context, old: Self.lines, new: Self.lines) }
        let view = view(files)
        view.scroll(toFile: 1)
        view.scroll(toRow: view.document.fileRows[1] + 40)
        let before = view.anchor

        view.apply(style { $0.fontSize = 20 })

        #expect(view.anchor == before)
        #expect(view.topFile == 1)
    }

    @Test func aThemeChangeRepaintsTheColoursItKept() async throws {
        let files = try [file("a.swift", "@@ -1 +1 @@\n-let a = 1\n+var a = 1\n", old: "let a = 1\n", new: "var a = 1\n")]
        let view = view(files)
        await view.coloursSettled()

        view.apply(style { $0.darkTheme = "dracula" })

        let keyword = view.textView.layoutManager?.temporaryAttribute(
            .foregroundColor,
            atCharacterIndex: view.document.starts[2],
            effectiveRange: nil,
        ) as? NSColor
        #expect(try hex(keyword, in: .darkAqua) == "#ff79c6")
    }

    /// The bitmap's colour space moves exact values, so the check tells Mocha's blue-grey from the neutral system background.
    @Test func theReviewAndItsGutterTakeTheThemeBackground() throws {
        let files = try [file("a.txt", "@@ -1,2 +1,2 @@\n a\n-b\n+c\n", old: "a\nb\n", new: "a\nc\n")]
        let view = view(files)
        view.apply(style { $0.darkTheme = "catppuccin-mocha" })
        view.layoutSubtreeIfNeeded()

        let image = try #require(view.bitmapImageRepForCachingDisplay(in: view.bounds))
        view.cacheDisplay(in: view.bounds, to: image)
        for column in [2, image.pixelsWide - 10] {
            let pixel = try #require(image.colorAt(x: column, y: image.pixelsHigh - 10)?.usingColorSpace(.sRGB))
            #expect(pixel.brightnessComponent < 0.3 && pixel.blueComponent > pixel.redComponent + 0.04, "column \(column)")
        }
    }

    /// A review is read only, so a band would mark a line nobody types in.
    @Test func aReviewHasNoCurrentLine() throws {
        let files = try [file("a.txt", "@@ -1,2 +1,2 @@\n a\n-b\n+c\n", old: "a\nb\n", new: "a\nc\n")]
        let view = view(files)
        view.textView.setSelectedRange(NSRange(location: view.document.starts[2], length: 0))

        #expect((view.textView as? EditorTextView)?.currentLineBand == nil)
    }
}
