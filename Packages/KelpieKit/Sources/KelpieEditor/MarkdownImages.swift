import CoreGraphics
import Foundation
import ImageIO

/// Local images for the reader. Remote ones never load, so a document cannot make Kelpie fetch anything.
enum MarkdownImages {
    static let limit = 16 << 20
    static let pixels = 100_000_000

    /// Nil for anything but a regular file within `limit` bytes and `pixelBudget` pixels. A FIFO or a device would block the read,
    /// and a small file can still decode to gigabytes. The image shrinks to `maxPixels` on its longer side and never grows.
    static func load(_ url: URL, maxPixels: Int, pixelBudget: Int = pixels) -> CGImage? {
        guard url.isFileURL,
              let values = try? url.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey]),
              values.isRegularFile == true, (values.fileSize ?? .max) <= limit,
              let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width = properties[kCGImagePropertyPixelWidth] as? Int,
              let height = properties[kCGImagePropertyPixelHeight] as? Int,
              case let (count, overflow) = width.multipliedReportingOverflow(by: height), !overflow, count <= pixelBudget
        else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceThumbnailMaxPixelSize: min(maxPixels, max(width, height)),
            kCGImageSourceCreateThumbnailWithTransform: true,
        ]
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
    }
}
