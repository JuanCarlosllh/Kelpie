import AppKit
import KelpieCore
@testable import KelpieEditor
import Testing

/// Views no longer clip their drawing to their bounds, so a gutter that paints its whole dirty rectangle hides the text.
@MainActor
struct EditorRenderTests {
    private let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 600, height: 400), styleMask: [.titled], backing: .buffered, defer: false)

    private func rendered(
        _ text: String,
        style: EditorStyle = EditorStyle(),
        marks: [LineMark] = [],
        appearance: NSAppearance.Name = .darkAqua,
    ) throws -> (image: NSBitmapImageRep, gutter: Int) {
        let path = NSTemporaryDirectory() + "render-\(UUID().uuidString).txt"
        try Data(text.utf8).write(to: URL(filePath: path))
        let editor = try EditorView(file: TextFile.read(path))
        editor.apply(style)
        editor.changeMarks = marks
        window.appearance = NSAppearance(named: appearance)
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

    private func theme(light: String, dark: String) -> EditorStyle {
        var settings = EditorSettings()
        settings.lightTheme = light
        settings.darkTheme = dark
        return EditorStyle(settings: settings)
    }

    /// The bitmap's colour space moves exact values, so the checks tell the themes apart from the system colours instead.
    @Test func eachModePaintsTheBackgroundOfItsThemeUnderTheTextAndTheGutter() throws {
        let style = theme(light: "catppuccin-latte", dark: "catppuccin-mocha")
        let dark = try rendered("let value = 1\n", style: style, appearance: .darkAqua).image
        let light = try rendered("let value = 1\n", style: style, appearance: .aqua).image

        let corner = { (image: NSBitmapImageRep) in try #require(image.colorAt(x: image.pixelsWide - 10, y: image.pixelsHigh - 10)?.usingColorSpace(.sRGB)) }
        let gutter = { (image: NSBitmapImageRep) in try #require(image.colorAt(x: 2, y: image.pixelsHigh - 10)?.usingColorSpace(.sRGB)) }
        let mocha = try corner(dark)
        let latte = try corner(light)
        #expect(mocha.brightnessComponent < 0.3 && mocha.blueComponent > mocha.redComponent + 0.04)
        #expect(latte.brightnessComponent > 0.9 && latte.brightnessComponent < 0.98)
        #expect(try abs(gutter(dark).brightnessComponent - mocha.brightnessComponent) < 0.01)
        #expect(try abs(gutter(light).brightnessComponent - latte.brightnessComponent) < 0.01)
    }

    /// Without numbers the gutter keeps only the column where the branch's changes show.
    @Test func numbersOffLeaveNoDigitsButKeepTheChangeMarks() throws {
        var settings = EditorSettings()
        settings.showsLineNumbers = false
        let text = String(repeating: "let value = 1\n", count: 30)
        let (image, gutter) = try rendered(text, style: EditorStyle(settings: settings), marks: [LineMark(kind: .added, line: 1, count: 3, oldLines: [])])

        let scale = Int(window.backingScaleFactor)
        #expect(pixels(in: image, columns: 0 ..< max(0, gutter - 4 * scale), brighterThan: 0.4) == 0)
        let mark = (0 ..< image.pixelsHigh).contains { row in
            guard let rgb = image.colorAt(x: gutter - scale, y: row)?.usingColorSpace(.sRGB) else { return false }
            return rgb.greenComponent > rgb.redComponent + 0.2
        }
        #expect(mark)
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
