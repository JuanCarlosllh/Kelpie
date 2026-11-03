import CoreGraphics
import Foundation
import ImageIO
@testable import KelpieEditor
import Testing
import UniformTypeIdentifiers

/// A README can point an image anywhere, so loading one must never block, never fetch and never exhaust memory.
struct MarkdownImagesTests {
    private let folder: String

    init() throws {
        folder = try FileManager.default.url(
            for: .itemReplacementDirectory, in: .userDomainMask, appropriateFor: URL(fileURLWithPath: NSTemporaryDirectory()), create: true,
        ).path
    }

    private func png(_ name: String, width: Int, height: Int) throws -> URL {
        let url = URL(filePath: folder + "/" + name)
        let context = try #require(CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue,
        ))
        let destination = try #require(CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil))
        try CGImageDestinationAddImage(destination, #require(context.makeImage()), nil)
        #expect(CGImageDestinationFinalize(destination))
        return url
    }

    @Test func aSmallImageKeepsItsSize() throws {
        let image = try #require(MarkdownImages.load(png("small.png", width: 40, height: 20), maxPixels: 1000))

        #expect((image.width, image.height) == (40, 20))
    }

    @Test func aLargeImageShrinksToTheLimitKeepingItsShape() throws {
        let image = try #require(MarkdownImages.load(png("wide.png", width: 3000, height: 300), maxPixels: 1000))

        #expect((image.width, image.height) == (1000, 100))
    }

    @Test func anImageWithTooManyPixelsIsRefusedBeforeItDecodes() throws {
        #expect(try MarkdownImages.load(png("many.png", width: 400, height: 400), maxPixels: 1000, pixelBudget: 100_000) == nil)
    }

    /// Opening a FIFO for reading would wait for a writer forever.
    @Test func aFIFOIsRefusedWithoutBlocking() {
        let path = folder + "/pipe.png"
        #expect(mkfifo(path, 0o600) == 0)

        #expect(MarkdownImages.load(URL(filePath: path), maxPixels: 1000) == nil)
    }

    @Test func aFileOverTheSizeLimitIsRefused() throws {
        let url = URL(filePath: folder + "/huge.png")
        FileManager.default.createFile(atPath: url.path, contents: nil)
        let handle = try FileHandle(forWritingTo: url)
        try handle.truncate(atOffset: UInt64(MarkdownImages.limit + 1))
        try handle.close()

        #expect(MarkdownImages.load(url, maxPixels: 1000) == nil)
    }

    @Test(arguments: ["https://example.com/a.png", "file:///no/such/image.png"])
    func aRemoteOrMissingImageIsRefused(address: String) throws {
        #expect(try MarkdownImages.load(#require(URL(string: address)), maxPixels: 1000) == nil)
    }
}
