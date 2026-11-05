import AppKit
import KelpieCore
@testable import KelpieUI
import Testing

/// A colour the settings offer but the bundle lacks would leave the Dock on the old icon without a word.
@MainActor
struct DockIconTests {
    @Test func automaticHasNoImageSoTheBundleIconShows() {
        #expect(DockIcon.image(for: .automatic) == nil)
    }

    /// Only an empty tile lets the Dock draw the bundle icon itself, light, teal or tinted as macOS asks.
    @Test func aColourDrawsInTheDockTileAndAutomaticHandsTheTileBack() throws {
        let tile = NSApplication.shared.dockTile
        let icon = DockIcon()

        icon.apply(.ochre)
        let view = try #require(tile.contentView as? NSImageView)
        #expect(view.image?.size == NSSize(width: 256, height: 256))
        #expect(view.frame.size == tile.size)

        icon.apply(.automatic)
        #expect(tile.contentView == nil)
    }

    @Test(arguments: AppIconStyle.allCases.filter { $0 != .automatic })
    func everyColourHasAnImageOnTheDockGrid(style: AppIconStyle) throws {
        let image = try #require(DockIcon.image(for: style))
        let pixels = try #require(image.cgImage(forProposedRect: nil, context: nil, hints: nil)).bitmap

        #expect(image.size == NSSize(width: 256, height: 256))
        #expect(pixels.alpha(column: 12, row: 128) == 0, "the 100 of 1024 margin stays empty, as in other Dock icons")
        #expect(pixels.alpha(column: 128, row: 128) == 255)
    }
}

private extension CGImage {
    var bitmap: NSBitmapImageRep {
        NSBitmapImageRep(cgImage: self)
    }
}

private extension NSBitmapImageRep {
    func alpha(column: Int, row: Int) -> Int {
        let scale = pixelsWide / 256
        return Int(((colorAt(x: column * scale, y: row * scale)?.alphaComponent ?? 0) * 255).rounded())
    }
}
