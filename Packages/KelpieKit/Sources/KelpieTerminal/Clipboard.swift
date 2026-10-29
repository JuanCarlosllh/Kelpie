import AppKit
import GhosttyKit

struct ClipboardContent: Sendable {
    let mime: String
    let data: Data

    static func copy(_ contents: UnsafePointer<ghostty_clipboard_content_s>?, count: Int) -> [ClipboardContent] {
        guard let contents else { return [] }
        return (0 ..< count).compactMap { index in
            let content = contents[index]
            guard let mime = content.mime else { return nil }
            let data = content.data.map { Data(bytes: $0, count: content.len) } ?? Data()
            return ClipboardContent(mime: String(cString: mime), data: data)
        }
    }
}

struct ClipboardState: @unchecked Sendable {
    /// Ghostty owns this pointer until the request is completed or denied.
    let raw: UnsafeMutableRawPointer?
}

@MainActor
enum Clipboard {
    static func read(_ mimes: [String]) -> [ClipboardContent] {
        mimes.filter { $0 == "text/plain" }.compactMap { mime in
            NSPasteboard.general.string(forType: .string).map { ClipboardContent(mime: mime, data: Data($0.utf8)) }
        }
    }

    static func available() -> [String] {
        NSPasteboard.general.availableType(from: [.string]) == nil ? [] : ["text/plain"]
    }

    static func write(_ contents: [ClipboardContent]) {
        guard let text = contents.first(where: { $0.mime == "text/plain" }).flatMap({ String(data: $0.data, encoding: .utf8) }) else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
    }

    static func complete(
        _ surface: ghostty_surface_t,
        contents: [ClipboardContent],
        available: [String],
        state: ClipboardState,
        confirmed: Bool = false,
    ) {
        var strings: [UnsafeMutablePointer<CChar>] = []
        var buffers: [UnsafeMutableRawPointer] = []
        defer {
            strings.forEach { free($0) }
            buffers.forEach { $0.deallocate() }
        }
        var cContents: [ghostty_clipboard_content_s] = []
        for content in contents {
            guard let mime = strdup(content.mime) else { continue }
            strings.append(mime)
            let buffer = UnsafeMutableRawPointer.allocate(byteCount: max(content.data.count, 1), alignment: 1)
            buffers.append(buffer)
            content.data.withUnsafeBytes { source in
                if let base = source.baseAddress { buffer.copyMemory(from: base, byteCount: source.count) }
            }
            cContents.append(ghostty_clipboard_content_s(mime: mime, data: buffer.assumingMemoryBound(to: CChar.self), len: content.data.count))
        }
        var cAvailable: [UnsafePointer<CChar>?] = []
        for mime in available {
            guard let string = strdup(mime) else { continue }
            strings.append(string)
            cAvailable.append(UnsafePointer(string))
        }
        cContents.withUnsafeBufferPointer { contentsBuffer in
            cAvailable.withUnsafeBufferPointer { availableBuffer in
                var complete = ghostty_clipboard_complete_s(
                    contents: contentsBuffer.baseAddress,
                    contents_len: contentsBuffer.count,
                    available: availableBuffer.baseAddress,
                    available_len: availableBuffer.count,
                    confirmed: confirmed,
                    remember: false,
                )
                ghostty_surface_complete_clipboard_request(surface, &complete, state.raw)
            }
        }
    }
}
