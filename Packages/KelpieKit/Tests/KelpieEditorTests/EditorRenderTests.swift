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
        selection: NSRange? = nil,
    ) throws -> (image: NSBitmapImageRep, gutter: Int) {
        let path = NSTemporaryDirectory() + "render-\(UUID().uuidString).txt"
        try Data(text.utf8).write(to: URL(filePath: path))
        let editor = try EditorView(file: TextFile.read(path))
        editor.apply(style)
        editor.changeMarks = marks
        if let selection { editor.textView.setSelectedRange(selection) }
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

    private func settings(_ change: (inout EditorSettings) -> Void) -> EditorStyle {
        var settings = EditorSettings()
        change(&settings)
        return EditorStyle(settings: settings)
    }

    /// Brightness of the pixel at a point of the text, measured from the left edge of the view.
    private func brightness(in image: NSBitmapImageRep, at left: CGFloat, line: Int, lineHeight: CGFloat) -> CGFloat {
        let scale = CGFloat(image.pixelsWide) / 600
        let row = Int((4 + (CGFloat(line) + 0.5) * lineHeight) * scale)
        return image.colorAt(x: Int(left * scale), y: row)?.usingColorSpace(.sRGB)?.brightnessComponent ?? 0
    }

    @Test func theCurrentLineIsBandedAcrossTheText() throws {
        let text = String(repeating: "let value = 1\n", count: 30)
        let line = NSLayoutManager().defaultLineHeight(for: EditorStyle().font)
        let start = (text as NSString).range(of: "let", options: [], range: NSRange(location: 28, length: 20)).location
        let (image, _) = try rendered(text, selection: NSRange(location: start, length: 0))

        #expect(brightness(in: image, at: 590, line: 2, lineHeight: line) > brightness(in: image, at: 590, line: 5, lineHeight: line) + 0.01)
    }

    @Test func noCurrentLineWhenTheSettingIsOff() throws {
        let text = String(repeating: "let value = 1\n", count: 30)
        let line = NSLayoutManager().defaultLineHeight(for: EditorStyle().font)
        let (image, _) = try rendered(text, style: settings { $0.highlightsLine = false }, selection: NSRange(location: 28, length: 0))

        #expect(abs(brightness(in: image, at: 590, line: 2, lineHeight: line) - brightness(in: image, at: 590, line: 5, lineHeight: line)) < 0.005)
    }

    @Test func thePageGuideIsAColumnAtItsCharacterCount() throws {
        let style = settings { $0.pageGuide = 40; $0.highlightsLine = false }
        let (image, gutter) = try rendered("x\n", style: style)
        let scale = CGFloat(image.pixelsWide) / 600
        let column = CGFloat(gutter) / scale + 4 + 5 + 40 * style.advance
        let line = NSLayoutManager().defaultLineHeight(for: style.font)

        let guide = brightness(in: image, at: column + 0.5, line: 10, lineHeight: line)
        #expect(guide > brightness(in: image, at: column + 6, line: 10, lineHeight: line) + 0.03)
    }

    @Test func invisiblesMarkTheSpacesBetweenWordsOnlyWhenAsked() throws {
        let text = "a" + String(repeating: " ", count: 20) + "b\n"
        let marked = try rendered(text, style: settings { $0.invisibles = .all; $0.highlightsLine = false })
        let plain = try rendered(text, style: settings { $0.highlightsLine = false })
        let scale = Int(window.backingScaleFactor)
        let gap = (marked.gutter + 30 * scale) ..< (marked.gutter + 120 * scale)

        #expect(pixels(in: marked.image, columns: gap, brighterThan: 0.2) > 0)
        #expect(pixels(in: plain.image, columns: gap, brighterThan: 0.2) == 0)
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
