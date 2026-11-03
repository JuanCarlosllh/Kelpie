import AppKit
import ImageIO
@testable import KelpieEditor
import Testing
import UniformTypeIdentifiers

/// The reader draws a document as one text, so each block must carry what makes it look right in that text.
struct MarkdownTextTests {
    private let folder: String
    private let rendering: MarkdownRendering

    init() throws {
        folder = try FileManager.default.url(
            for: .itemReplacementDirectory, in: .userDomainMask, appropriateFor: URL(fileURLWithPath: NSTemporaryDirectory()), create: true,
        ).path
        let fixture = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent().appending(path: "Fixtures/reader.md")
        try Self.png(at: folder + "/logo.png", width: 64, height: 32)
        rendering = try MarkdownText.build(String(contentsOf: fixture, encoding: .utf8), path: folder + "/reader.md")
    }

    private static func png(at path: String, width: Int, height: Int) throws {
        let context = try #require(CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue,
        ))
        let destination = try #require(CGImageDestinationCreateWithURL(URL(filePath: path) as CFURL, UTType.png.identifier as CFString, 1, nil))
        try CGImageDestinationAddImage(destination, #require(context.makeImage()), nil)
        #expect(CGImageDestinationFinalize(destination))
    }

    private func attributes(of words: String) throws -> [NSAttributedString.Key: Any] {
        let range = (rendering.text.string as NSString).range(of: words)
        try #require(range.location != NSNotFound, "\(words) is not in the text")
        return rendering.text.attributes(at: range.location, effectiveRange: nil)
    }

    private func blocks(of words: String) throws -> [NSTextBlock] {
        try (attributes(of: words)[.paragraphStyle] as? NSParagraphStyle)?.textBlocks ?? []
    }

    @Test func codeIsMonospacedOnATintedBlock() throws {
        let font = try #require(attributes(of: "let answer = 42")[.font] as? NSFont)
        let block = try #require(blocks(of: "let answer = 42").last)

        #expect(font.fontDescriptor.symbolicTraits.contains(.monoSpace))
        #expect(block.backgroundColor != nil)
    }

    /// In the body colour on a faint tint, inline code read as plain text.
    @Test func inlineCodeHasItsOwnColourAndTint() throws {
        let code = try attributes(of: "inline code")

        #expect(code[.foregroundColor] as? NSColor == MarkdownStyle.inlineCode)
        #expect(try attributes(of: "A paragraph")[.foregroundColor] as? NSColor != MarkdownStyle.inlineCode)
        #expect(code[.inlineCode] != nil)
        #expect(code[.backgroundColor] == nil)
    }

    @Test func eachCodeBlockIsListedWithItsLanguageForColouring() {
        let code = rendering.code.map { ($0.language, (rendering.text.string as NSString).substring(with: $0.range)) }

        #expect(code.map(\.0) == ["yaml", "swift", "mermaid", nil, nil])
        #expect(code.first?.1 == "status: draft\ntitle: Reader fixture")
        #expect(code.dropFirst().first?.1 == "let answer = 42\nprint(answer)")
    }

    @Test func aQuoteHasABarOnItsLeadingEdgeAndHoldsItsListAndCode() throws {
        let quote = try #require(blocks(of: "Quoted wisdom").first)

        #expect(quote.width(for: .border, edge: .minX) > 0)
        #expect(try blocks(of: "Quoted item").first === quote)
        #expect(try blocks(of: "quoted code").first === quote)
        #expect(try blocks(of: "quoted code").last?.backgroundColor != nil)
    }

    /// AppKit fills a block's background over its margins too, which joined consecutive code blocks and tinted a list's indent.
    @Test func codeTintStaysInsideTheMargins() throws {
        let block = try #require(blocks(of: "let answer = 42").last)
        let bitmap = try #require(NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: 100, pixelsHigh: 100, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
            colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0,
        ))
        block.backgroundColor = .red
        block.setWidth(20, type: .absoluteValueType, for: .margin)

        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
        block.drawBackground(withFrame: NSRect(x: 0, y: 0, width: 100, height: 100), in: NSView(), characterRange: NSRange(), layoutManager: NSLayoutManager())
        NSGraphicsContext.current = nil

        #expect(bitmap.colorAt(x: 10, y: 50)?.alphaComponent == 0)
        #expect(bitmap.colorAt(x: 50, y: 10)?.alphaComponent == 0)
        #expect(bitmap.colorAt(x: 50, y: 50)?.alphaComponent == 1)
    }

    @Test func tableCellsKeepTheirColumnAndAlignment() throws {
        for (words, column, alignment) in [("Left", 0, NSTextAlignment.left), ("Center", 1, .center), ("Right", 2, .right)] {
            let cell = try #require(blocks(of: words).last as? NSTextTableBlock)
            let style = try #require(attributes(of: words)[.paragraphStyle] as? NSParagraphStyle)

            #expect(cell.startingColumn == column)
            #expect(style.alignment == alignment)
        }
    }

    @Test func listItemsStartWithTheirMarker() {
        let text = rendering.text.string

        for marker in ["•\tFirst bullet", "1.\tFirst number", "2.\tSecond number", "☐\tOpen task", "☑\tDone task"] {
            #expect(text.contains(marker), "missing \(marker)")
        }
    }

    @Test func aNestedItemIsIndentedFurtherThanItsParent() throws {
        let outer = try #require(attributes(of: "First bullet")[.paragraphStyle] as? NSParagraphStyle)
        let inner = try #require(attributes(of: "Nested bullet")[.paragraphStyle] as? NSParagraphStyle)

        #expect(inner.headIndent > outer.headIndent)
    }

    @Test func codeAndTablesInsideAListAreIndentedWithTheItem() throws {
        let code = try blocks(of: "nested code")
        let table = try #require((blocks(of: "Inner").last as? NSTextTableBlock)?.table)

        #expect(code.last.map { Double($0.width(for: .margin, edge: .minX)) } == MarkdownStyle.indent)
        #expect(Double(table.width(for: .margin, edge: .minX)) == MarkdownStyle.indent)
    }

    @Test func aLocalImageIsAnAttachmentWithinTheColumn() throws {
        let attachment = try #require(attributes(of: "\u{FFFC}")[.attachment] as? NSTextAttachment)

        #expect(attachment.bounds.size == CGSize(width: 64, height: 32))
        #expect(attachment.bounds.width <= MarkdownStyle.column(.medium))
    }

    @Test func aRemoteImageShowsItsAltTextAsALinkAndAMissingOneAsText() throws {
        #expect(try attributes(of: "Remote badge")[.link] as? URL == URL(string: "https://img.example.com/badge.svg"))
        #expect(try attributes(of: "Missing picture")[.attachment] == nil)
        #expect(try attributes(of: "Missing picture")[.link] == nil)
    }

    @Test func onlyLinksTheReaderCanFollowAreLinks() throws {
        let web = try #require(URL(string: "https://github.com"))
        let other = URL(filePath: folder + "/other.md").absoluteString + "#usage"

        #expect(try attributes(of: "GitHub")[.link] as? URL == web)
        #expect(try (attributes(of: "Other doc")[.link] as? URL)?.absoluteString == other)
        #expect(try attributes(of: "Mail me")[.link] == nil)
        #expect(rendering.links.contains(web))
        #expect(rendering.links.map(\.absoluteString).contains(other))
    }

    @Test func headingsAreListedWithGitHubsAnchors() {
        #expect(rendering.headings.map(\.anchor) == ["reader-fixture", "lists", "code", "quotes", "tables", "images", "nesting", "usage", "usage-1"])
        #expect(rendering.headings.map(\.level) == [1, 2, 2, 2, 2, 2, 2, 2, 2])
    }

    @Test func frontMatterNeverShowsAsARuleOrAHeading() {
        #expect(!rendering.headings.contains { $0.anchor.contains("status") })
        #expect(rendering.text.string.hasPrefix("status: draft"))
    }

    @Test func aCollapsibleSectionShowsItsSummaryAndItsContent() throws {
        let font = try #require(attributes(of: "More details")[.font] as? NSFont)

        #expect(font.fontDescriptor.symbolicTraits.contains(.bold))
        #expect(rendering.text.string.contains("Hidden item"))
    }

    /// Without a font a run falls back to Helvetica 12, and without a full width a block's lines spread apart.
    @Test func everyRunHasAFontAndEveryBlockFillsItsWidth() {
        let whole = NSRange(location: 0, length: rendering.text.length)
        rendering.text.enumerateAttribute(.font, in: whole) { font, range, _ in
            #expect(font != nil, "no font at \(range)")
        }
        rendering.text.enumerateAttribute(.paragraphStyle, in: whole) { style, _, _ in
            for block in (style as? NSParagraphStyle)?.textBlocks ?? [] where !(block is NSTextTableBlock) {
                #expect(block.contentWidth == 100 && block.contentWidthValueType == .percentageValueType)
            }
        }
    }
}
