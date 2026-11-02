import AppKit
import KelpieCore
@testable import KelpieEditor
import Testing

/// Views no longer clip their drawing to their bounds, so a gutter that paints its whole dirty rectangle hides the text.
@MainActor
struct EditorRenderTests {
    private let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 600, height: 400), styleMask: [.titled], backing: .buffered, defer: false)

    private func rendered(_ text: String) throws -> (image: NSBitmapImageRep, gutter: Int) {
        let path = NSTemporaryDirectory() + "render-\(UUID().uuidString).txt"
        try Data(text.utf8).write(to: URL(filePath: path))
        let editor = try EditorView(file: TextFile.read(path))
        window.appearance = NSAppearance(named: .darkAqua)
        editor.frame = NSRect(x: 0, y: 0, width: 600, height: 400)
        window.contentView = editor
        editor.layoutSubtreeIfNeeded()
        let image = try #require(editor.bitmapImageRepForCachingDisplay(in: editor.bounds))
        editor.cacheDisplay(in: editor.bounds, to: image)
        let gutter = Int((editor.verticalRulerView?.ruleThickness ?? 0) * window.backingScaleFactor)
        return (image, gutter)
    }

    private func pixels(in image: NSBitmapImageRep, columns: Range<Int>, brighterThan level: Double) -> Int {
        columns.reduce(0) { count, column in
            count + (0 ..< image.pixelsHigh).count { row in (image.colorAt(x: column, y: row)?.brightnessComponent ?? 0) > level }
        }
    }

    @Test func theTextShowsBesideTheLineNumbers() throws {
        let (image, gutter) = try rendered(String(repeating: "let value = 1\n", count: 30))

        #expect(pixels(in: image, columns: gutter ..< image.pixelsWide, brighterThan: 0.7) > 0)
        #expect(pixels(in: image, columns: 0 ..< gutter, brighterThan: 0.4) > 0)
    }
}

/// A tab dragged over an editor must reach the pane that splits, though the text accepts the file promises that carry it.
@MainActor
struct EditorDragTests {
    private static let tab = NSPasteboard.PasteboardType("dev.kelpie.test.tab")
    private static let promise = NSPasteboard.PasteboardType("com.apple.NSFilePromiseItemMetaData")

    private func editor(in host: NSView) throws -> EditorView {
        let path = NSTemporaryDirectory() + "drag-\(UUID().uuidString).txt"
        try Data("text\n".utf8).write(to: URL(filePath: path))
        let editor = try EditorView(file: TextFile.read(path))
        host.addSubview(editor)
        return editor
    }

    @Test func aDragThatAnEnclosingViewTakesGoesToThatView() throws {
        let host = NSView()
        host.registerForDraggedTypes([Self.tab])
        let editor = try editor(in: host)

        #expect(editor.dragHost(for: [Self.promise, Self.tab]) === host)
    }

    @Test func otherDragsStayWithTheText() throws {
        let host = NSView()
        host.registerForDraggedTypes([Self.tab])
        let editor = try editor(in: host)

        #expect(editor.dragHost(for: [.string]) == nil)
        #expect(editor.dragHost(for: [Self.promise]) == nil)
    }
}
