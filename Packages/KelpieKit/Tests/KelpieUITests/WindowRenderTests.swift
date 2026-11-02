import AppKit
import KelpieCore
@testable import KelpieUI
import Testing

@MainActor
struct WindowRenderTests {
    @Test func capturesLayerContentOfACoveredWindow() async throws {
        let window = Self.window()
        window.orderBack(nil)
        CATransaction.flush()
        defer { window.orderOut(nil) }

        let png = try await WindowRender.png(of: window)

        let image = try #require(NSBitmapImageRep(data: png))
        #expect(image.pixelsWide == Int(window.frame.width * window.backingScaleFactor))
        let center = try #require(image.colorAt(x: image.pixelsWide / 2, y: image.pixelsHigh / 2)?.usingColorSpace(.sRGB))
        #expect(center.redComponent > 0.9 && center.greenComponent < 0.2 && center.blueComponent < 0.2)
    }

    @Test func aWindowThatIsNotOnScreenIsNoWindow() async {
        await #expect(throws: CaptureError.noWindow) { try await WindowRender.png(of: Self.window()) }
    }

    /// A layer-hosting view, like a Metal terminal, draws nothing through the view tree.
    private static func window() -> NSWindow {
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 64, height: 64), styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        let view = NSView()
        view.layer = CALayer()
        view.layer?.backgroundColor = CGColor(srgbRed: 1, green: 0, blue: 0, alpha: 1)
        view.wantsLayer = true
        window.contentView = view
        return window
    }
}
