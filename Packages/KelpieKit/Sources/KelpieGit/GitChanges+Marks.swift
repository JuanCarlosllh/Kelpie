import Foundation
import KelpieCore

public extension GitChanges {
    func base(ofFile path: String) async throws(ChangeError) -> String? {
        let repository = try await repository(of: (path as NSString).deletingLastPathComponent)
        let root = repository.root
        guard path.hasPrefix(root + "/"), let head = try await currentHead(in: root) else { throw .noCommits }
        let relative = String(path.dropFirst(root.count + 1))
        let start = try await base(of: head, in: root)?.mergeBase ?? head
        let index = Self.copy(index: repository.index)
        defer { if let index { try? FileManager.default.removeItem(atPath: index) } }
        let changes = try await GitChangeOutput.diff(output(root, ["diff"] + Self.listFlags + [start, "--"], index: index))
        let original = changes.first { $0.path == relative }?.previousPath ?? relative
        let size = try await git(["-C", root, "cat-file", "-s", "\(start):\(original)"])
        guard size.status == 0, let bytes = Int(size.output.trimmingCharacters(in: .newlines)), bytes <= Self.fileLimit else { return nil }
        let blob = try await git(["-C", root, "cat-file", "blob", "\(start):\(original)"])
        guard blob.status == 0 else { return nil }
        return String(bytes: blob.data, encoding: .utf8)
    }

    /// The buffer goes in on stdin, so the marks follow typing that is not saved yet.
    func marks(between base: String, and text: String) async throws(ChangeError) -> [LineMark] {
        let folder = NSTemporaryDirectory()
        let file = (folder as NSString).appendingPathComponent("kelpie-base-\(UUID().uuidString)")
        guard FileManager.default.createFile(atPath: file, contents: Data(base.utf8)) else { throw .failed }
        defer { try? FileManager.default.removeItem(atPath: file) }
        let arguments = ["-C", folder, "diff", "--no-index", "-U0", "--no-color", "--no-ext-diff", "--no-textconv", "--", file, "-"]
        let result = try await git(arguments, input: Data(text.utf8))
        // `diff --no-index` exits 1 when the two differ.
        guard result.status == 0 || result.status == 1, let patch = String(bytes: result.data, encoding: .utf8) else { throw .failed }
        guard case let .hunks(hunks) = try? PatchParser.body(ofGitDiff: patch) else { return [] }
        return LineMarks.marks(from: hunks)
    }
}
