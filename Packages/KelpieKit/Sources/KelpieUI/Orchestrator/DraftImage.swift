import AppKit
import UniformTypeIdentifiers

/// An image attached to the draft. It reaches a file only when the message is sent.
struct DraftImage: Identifiable, Equatable {
    let id = UUID()
    let data: Data
    let fileExtension: String
    let preview: NSImage

    static func == (lhs: DraftImage, rhs: DraftImage) -> Bool {
        lhs.id == rhs.id
    }

    /// Claude reads only these formats, so any other image goes as PNG.
    private static let readable: Set<String> = ["png", "jpg", "jpeg", "gif", "webp"]

    init?(data: Data, fileExtension: String) {
        guard let preview = NSImage(data: data) else { return nil }
        let lowered = fileExtension.lowercased()
        if Self.readable.contains(lowered) {
            self.data = data
            self.fileExtension = lowered
        } else {
            guard let tiff = preview.tiffRepresentation, let png = NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:]) else {
                return nil
            }
            self.data = png
            self.fileExtension = "png"
        }
        self.preview = preview
    }

    static let pasteboardTypes: [NSPasteboard.PasteboardType] = [.fileURL, .png, .tiff]

    /// Image files first, as Finder copies them with their names as text. Then a picture, unless text that is more than a link
    /// came with it, as when a web page's selection holds an image. A browser's Copy Image adds only the image's link.
    static func read(from pasteboard: NSPasteboard) -> [DraftImage] {
        let options: [NSPasteboard.ReadingOptionKey: Any] = [
            .urlReadingFileURLsOnly: true, .urlReadingContentsConformToTypes: [UTType.image.identifier],
        ]
        if let files = pasteboard.readObjects(forClasses: [NSURL.self], options: options) as? [URL], !files.isEmpty {
            return files.compactMap { file in (try? Data(contentsOf: file)).flatMap { DraftImage(data: $0, fileExtension: file.pathExtension) } }
        }
        if let text = pasteboard.string(forType: .string), !isLink(text) { return [] }
        if let png = pasteboard.data(forType: .png) { return DraftImage(data: png, fileExtension: "png").map { [$0] } ?? [] }
        if let tiff = pasteboard.data(forType: .tiff) { return DraftImage(data: tiff, fileExtension: "tiff").map { [$0] } ?? [] }
        return []
    }

    private static func isLink(_ text: String) -> Bool {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.wholeMatch(of: /https?:\/\/\S+/) != nil
    }
}
