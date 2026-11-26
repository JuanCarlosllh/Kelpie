import AppKit
@testable import KelpieUI
import Testing

/// A code box in a window behind the others, read back as the screen shows it.
@MainActor
struct ReplyBoxViewTests {
    private static let width: CGFloat = 600

    private static let codeTop = ReplyStyle.boxHeader + 1 + ReplyStyle.boxPadding

    /// Open, so a box long enough to fold still shows all its pages.
    private static func box(columns: Int, lines: Int = 3, title: String? = "bash") -> ReplyBox {
        let text = Array(repeating: String(repeating: "W", count: columns), count: lines).joined(separator: "\n")
        return ReplyBox(NSAttributedString(string: text, attributes: [.font: ReplyStyle.code, .foregroundColor: NSColor.white]), title: title, isOpen: true)
    }

    private static func bench(showing box: ReplyBox, revealing shown: ClosedRange<CGFloat>? = nil) -> (ScrollBench, SidewaysScrollView?) {
        let view = box.view(width: width)
        view.reveal(shown ?? 0 ... box.height, keeping: shown ?? 0 ... box.height)
        let holder = FlippedView(frame: NSRect(x: 0, y: 0, width: width, height: 700))
        holder.addSubview(view)
        let bench = ScrollBench(content: holder, size: holder.frame.size)
        bench.window.appearance = NSAppearance(named: .darkAqua)
        bench.settle()
        return (bench, view.subviews.compactMap { $0 as? SidewaysScrollView }.first)
    }

    private static func scroll(_ scroll: SidewaysScrollView, to left: CGFloat, in bench: ScrollBench) {
        scroll.contentView.scroll(to: NSPoint(x: left, y: 0))
        scroll.reflectScrolledClipView(scroll.contentView)
        bench.settle()
    }

    /// Whether the 40 points below `top` show text between two points of the box's width.
    private static func showsText(_ window: NSWindow, from left: CGFloat, to right: CGFloat, below top: CGFloat = codeTop) async throws -> Bool {
        let image = try #require(try await NSBitmapImageRep(data: WindowRender.png(of: window)))
        let scale = CGFloat(image.pixelsWide) / width
        for row in Int(top * scale) ..< Int((top + 40) * scale) {
            for column in Int(left * scale) ..< Int(right * scale) {
                if let colour = image.colorAt(x: column, y: row)?.usingColorSpace(.sRGB), colour.brightnessComponent > 0.7 { return true }
            }
        }
        return false
    }

    @Test func codeScrolledSidewaysShowsTheColumnsThatCameIntoView() async throws {
        let (bench, found) = Self.bench(showing: Self.box(columns: 400))
        defer { bench.close() }
        let scroll = try #require(found)
        #expect(try await Self.showsText(bench.window, from: 300, to: 580))

        Self.scroll(scroll, to: 1500, in: bench)

        #expect(try await Self.showsText(bench.window, from: 20, to: 280))
        #expect(try await Self.showsText(bench.window, from: 300, to: 580))
    }

    @Test func codeScrolledBackShowsItsFirstColumnsAgain() async throws {
        let (bench, found) = Self.bench(showing: Self.box(columns: 400))
        defer { bench.close() }
        let scroll = try #require(found)

        for left in [1500.0, 2400, 0] {
            Self.scroll(scroll, to: left, in: bench)
        }

        #expect(try await Self.showsText(bench.window, from: 20, to: 280))
        #expect(try await Self.showsText(bench.window, from: 300, to: 580))
    }

    @Test func aPageThatComesIntoViewAfterASidewaysScrollShowsTheScrolledColumns() async throws {
        let box = Self.box(columns: 400, lines: 100)
        let (bench, found) = Self.bench(showing: box, revealing: 0 ... 300)
        defer { bench.close() }
        let scroll = try #require(found)
        let secondPage = Self.codeTop + TextStack.pageHeight + 40

        Self.scroll(scroll, to: 1500, in: bench)
        box.view(width: Self.width).reveal(0 ... box.height, keeping: 0 ... box.height)
        bench.settle()

        #expect(box.text.pages.count > 1)
        #expect(try await Self.showsText(bench.window, from: 300, to: 580, below: secondPage))
    }

    @Test func aPageTakenAwayShowsTheScrolledColumnsWhenItComesBack() async throws {
        let box = Self.box(columns: 400, lines: 100)
        let (bench, found) = Self.bench(showing: box)
        defer { bench.close() }
        let scroll = try #require(found)
        let view = box.view(width: Self.width)

        view.reveal(900 ... 1000, keeping: 900 ... 1000)
        Self.scroll(scroll, to: 1500, in: bench)
        view.reveal(0 ... box.height, keeping: 0 ... box.height)
        bench.settle()

        #expect(try await Self.showsText(bench.window, from: 20, to: 280))
        #expect(try await Self.showsText(bench.window, from: 300, to: 580))
    }

    @Test func aTableScrolledSidewaysShowsTheColumnsThatCameIntoView() async throws {
        let (bench, found) = Self.bench(showing: Self.box(columns: 400, title: nil))
        defer { bench.close() }
        let scroll = try #require(found)

        Self.scroll(scroll, to: 1500, in: bench)

        #expect(try await Self.showsText(bench.window, from: 300, to: 580, below: ReplyStyle.boxPadding))
    }

    @Test func codeThatFitsItsBoxNeverScrolls() {
        let (bench, found) = Self.bench(showing: Self.box(columns: 20))
        defer { bench.close() }

        #expect(found == nil)
    }
}
