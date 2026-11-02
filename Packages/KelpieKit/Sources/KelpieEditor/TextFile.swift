import Foundation
import KelpieCore

public enum TextFileError: Error, Equatable, Sendable {
    case missing, unreadable, binary, notUTF8, tooLarge, folderMissing, saveFailed
}

extension TextFileError: CustomStringConvertible {
    public var description: String {
        switch self {
        case .missing: "the file does not exist"
        case .unreadable: "the file cannot be read"
        case .binary: "the file is binary"
        case .notUTF8: "the file is not UTF-8 text"
        case .tooLarge: "the file is larger than 8 MiB"
        case .folderMissing: "the folder of the file no longer exists"
        case .saveFailed: "the file could not be written"
        }
    }
}

/// The text is kept byte for byte, so line endings, a byte order mark and the final newline survive a save.
public struct TextFile: Equatable, Sendable {
    public static let limit = 8 << 20
    static let binaryProbe = 8 << 10

    public let path: String
    public let text: String

    public static func read(_ path: String) throws(TextFileError) -> TextFile {
        let url = URL(filePath: path)
        guard let size = try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize else { throw .missing }
        guard size <= limit else { throw .tooLarge }
        guard let data = try? Data(contentsOf: url) else { throw .unreadable }
        guard !data.prefix(binaryProbe).contains(0) else { throw .binary }
        guard let text = String(validating: data, as: UTF8.self) else { throw .notUTF8 }
        return TextFile(path: path, text: text)
    }

    public static func isBinary(_ path: String) -> Bool {
        guard let handle = FileHandle(forReadingAtPath: path) else { return false }
        defer { try? handle.close() }
        return (try? handle.read(upToCount: binaryProbe))?.contains(0) ?? false
    }

    /// Writes beside the file and swaps it in, which keeps its permissions. A link is followed, so it keeps pointing at the file.
    public static func write(_ text: String, to path: String) throws(TextFileError) {
        let target = URL(filePath: Folder.realPath(path) ?? path)
        guard Folder.exists(target.deletingLastPathComponent().path) else { throw .folderMissing }
        let files = FileManager.default
        do {
            guard files.fileExists(atPath: target.path) else {
                try Data(text.utf8).write(to: target, options: .atomic)
                return
            }
            let scratch = try files.url(for: .itemReplacementDirectory, in: .userDomainMask, appropriateFor: target, create: true)
            defer { try? files.removeItem(at: scratch) }
            let temporary = scratch.appending(path: target.lastPathComponent)
            try Data(text.utf8).write(to: temporary)
            _ = try files.replaceItemAt(target, withItemAt: temporary)
        } catch {
            Log.editor.error("save failed: \(String(describing: error), privacy: .private)")
            throw .saveFailed
        }
    }
}
