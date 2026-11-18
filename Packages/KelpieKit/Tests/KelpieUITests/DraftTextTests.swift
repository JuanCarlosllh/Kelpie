import AppKit
import Foundation
@testable import KelpieUI
import Testing

/// The field shows links as chips, and the draft the model keeps is plain text again.
@MainActor
struct DraftTextTests {
    @Test func aLinkBecomesOneChipAndReadsBackAsItsLink() throws {
        let text = "In this epic https://yourdomain.atlassian.net/browse/ACME-12345 we did the cutover."

        let shown = DraftText.attributed(text)

        let chip = try #require(shown.attribute(.attachment, at: 13, effectiveRange: nil) as? LinkChip)
        #expect(chip.url.absoluteString == "https://yourdomain.atlassian.net/browse/ACME-12345")
        #expect(shown.length == "In this epic ".count + 1 + " we did the cutover.".count)
        #expect(DraftText.plain(shown) == text)
    }

    @Test func textWithoutLinksStaysText() {
        let shown = DraftText.attributed("fix KEL-1 now")

        #expect(shown.string == "fix KEL-1 now")
        #expect(DraftText.plain(shown) == "fix KEL-1 now")
    }

    @Test func anImageClaudeCannotReadGoesAsPNG() throws {
        let image = NSImage(size: NSSize(width: 4, height: 4), flipped: false) { rect in
            NSColor.red.setFill()
            rect.fill()
            return true
        }
        let tiff = try #require(image.tiffRepresentation)

        let attached = try #require(DraftImage(data: tiff, fileExtension: "tiff"))

        #expect(attached.fileExtension == "png")
        #expect(NSImage(data: attached.data) != nil)
    }

    @Test func pasteIsEnabledForAScreenshotOnTheClipboard() {
        let view = ConversationTextView(usingTextLayoutManager: false)
        view.isRichText = true
        view.importsGraphics = false

        #expect(view.readablePasteboardTypes.contains(.png))
        #expect(view.readablePasteboardTypes.contains(.tiff))
    }

    @Test(arguments: [(nil, 1), ("https://example.com/cat.png", 1), ("Some text around a picture", 0)] as [(String?, Int)])
    func aPictureWinsUnlessRealTextCameWithIt(text: String?, expected: Int) throws {
        let pasteboard = NSPasteboard(name: NSPasteboard.Name("kelpie-test-\(UUID().uuidString)"))
        defer { pasteboard.releaseGlobally() }
        pasteboard.clearContents()
        try pasteboard.setData(#require(Self.png()), forType: .png)
        if let text { pasteboard.setString(text, forType: .string) }

        #expect(DraftImage.read(from: pasteboard).count == expected)
    }

    private static func png() -> Data? {
        let image = NSImage(size: NSSize(width: 4, height: 4), flipped: false) { rect in
            NSColor.blue.setFill()
            rect.fill()
            return true
        }
        return image.tiffRepresentation.flatMap { NSBitmapImageRep(data: $0)?.representation(using: .png, properties: [:]) }
    }
}
