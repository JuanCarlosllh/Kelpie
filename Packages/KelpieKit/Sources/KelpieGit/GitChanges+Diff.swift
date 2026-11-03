import Foundation
import KelpieCore

extension GitChanges {
    private enum Side {
        case revision(String, path: String)
        case file(String)
    }

    static let patchFlags = ["--no-ext-diff", "--no-color", "--no-textconv", "--no-relative", "-M", "-p"]

    public func diff(of file: String, in target: DiffTarget, options: DiffOptions = DiffOptions()) async throws(ChangeError) -> FileDiff {
        let repository = try await repository(of: target.root)
        let root = repository.root
        guard let head = try await currentHead(in: root) else { throw .noCommits }
        switch target.scope {
        case let .commit(hash):
            return try await commitDiff(of: file, in: hash, head: head, root: root, options: options)
        case .uncommitted, .branch:
            let index = Self.copy(index: repository.index)
            defer { if let index { try? FileManager.default.removeItem(atPath: index) } }
            var start = head
            if target.scope == .branch, let base = try await base(of: head, in: root) { start = base.mergeBase }
            return try await worktreeDiff(of: file, against: start, root: root, index: index, options: options)
        }
    }

    /// Only a hash reaches git as a revision, so a value from the socket cannot become an option.
    private func commitDiff(of path: String, in hash: String, head: String, root: String, options: DiffOptions) async throws(ChangeError) -> FileDiff {
        guard hash.count >= 7, hash.count <= 64, hash.allSatisfy(\.isHexDigit),
              try await isAncestor(hash, of: head, in: root)
        else { throw .notOnBranch }
        let tree = ["diff-tree", "--root", "-r", "--no-commit-id"]
        let changes = try await GitChangeOutput.diff(output(root, tree + Self.listFlags + [hash, "--"]))
        guard let change = changes.first(where: { $0.path == path }) else { return Self.unchanged(path) }
        return try await fileDiff(
            change,
            patch: tree + Self.patchFlags + options.flags + [hash, "--"] + Self.paths(of: change),
            whole: options.ignoresWhitespace ? tree + Self.patchFlags + options.wholeFlags + [hash, "--"] + Self.paths(of: change) : nil,
            old: change.status == .added ? nil : .revision("\(hash)^", path: change.previousPath ?? path),
            new: change.status == .deleted ? nil : .revision(hash, path: path),
            root: root,
        )
    }

    private func worktreeDiff(
        of path: String,
        against old: String,
        root: String,
        index: String?,
        options: DiffOptions,
    ) async throws(ChangeError) -> FileDiff {
        let changes = try await GitChangeOutput.diff(output(root, ["diff"] + Self.listFlags + [old, "--"], index: index))
        if let change = changes.first(where: { $0.path == path }) {
            return try await fileDiff(
                change,
                patch: ["diff"] + Self.patchFlags + options.flags + [old, "--"] + Self.paths(of: change),
                whole: options.ignoresWhitespace ? ["diff"] + Self.patchFlags + options.wholeFlags + [old, "--"] + Self.paths(of: change) : nil,
                old: change.status == .added ? nil : .revision(old, path: change.previousPath ?? path),
                new: change.status == .deleted ? nil : .file(path),
                root: root,
                index: index,
            )
        }
        let untracked = try await output(root, ["ls-files", "--others", "--exclude-standard", "-z", "--", path], index: index)
        guard !untracked.isEmpty else { return Self.unchanged(path) }
        let lines = Self.lineCount(of: "\(root)/\(path)")
        return try await fileDiff(
            FileChange(path: path, previousPath: nil, status: .untracked, additions: lines, deletions: lines.map { _ in 0 }),
            patch: ["diff", "--no-index", "--no-ext-diff", "--no-color", "--no-textconv"] + options.wholeFlags + ["--", "/dev/null", path],
            old: nil,
            new: .file(path),
            root: root,
            index: index,
        )
    }

    /// Sizes are checked before git reads either side, because a diff of a huge file would land in memory whole.
    private func fileDiff(
        _ change: FileChange,
        patch: [String],
        whole: [String]? = nil,
        old: Side?,
        new: Side?,
        root: String,
        index: String? = nil,
    ) async throws(ChangeError) -> FileDiff {
        var largest = 0
        for side in [old, new].compactMap(\.self) {
            largest = try await max(largest, size(of: side, in: root))
        }
        if largest > Self.fileLimit { return FileDiff(change: change, body: .tooLarge, oldText: nil, newText: nil) }
        let result = try await git(["-C", root] + patch, index: index)
        // `diff --no-index` exits 1 when the files differ.
        guard result.status == 0 || result.status == 1 else { throw .failed }
        guard let patchText = String(bytes: result.data, encoding: .utf8) else {
            return FileDiff(change: change, body: .notUTF8, oldText: nil, newText: nil)
        }
        let full = try await whole.asyncMap { command throws(ChangeError) in
            let result = try await git(["-C", root] + command, index: index)
            guard result.status == 0, let text = String(bytes: result.data, encoding: .utf8) else { throw .failed }
            return try parsed(text, from: command)
        }
        let (body, patchHunks) = try Self.ignoringWhitespace(parsed(patchText, from: patch), whole: full)
        guard case .hunks = body else { return FileDiff(change: change, body: body, oldText: nil, newText: nil, patchHunks: patchHunks) }
        let oldText = try await old.asyncMap { side throws(ChangeError) in try await contents(of: side, in: root) }
        let newText = try await new.asyncMap { side throws(ChangeError) in try await contents(of: side, in: root) }
        return FileDiff(change: change, body: body, oldText: oldText ?? nil, newText: newText ?? nil, patchHunks: patchHunks)
    }

    private func parsed(_ text: String, from command: [String]) throws(ChangeError) -> DiffBody {
        do {
            return try PatchParser.body(ofGitDiff: text)
        } catch {
            Log.git.error("git \(command[0], privacy: .public) printed a patch that does not parse: \(String(describing: error), privacy: .private)")
            throw .failed
        }
    }

    private func size(of side: Side, in root: String) async throws(ChangeError) -> Int {
        switch side {
        case let .revision(revision, path):
            try await Int(text(root, ["cat-file", "-s", "\(revision):\(path)"])) ?? 0
        case let .file(path):
            (try? FileManager.default.attributesOfItem(atPath: "\(root)/\(path)")[.size] as? Int) ?? 0
        }
    }

    /// A link's target is never followed, so its side stays uncoloured.
    private func contents(of side: Side, in root: String) async throws(ChangeError) -> String? {
        switch side {
        case let .revision(revision, path):
            try await String(bytes: output(root, ["cat-file", "blob", "\(revision):\(path)"]), encoding: .utf8)
        case let .file(path):
            Self.worktreeText("\(root)/\(path)")
        }
    }

    static func worktreeText(_ path: String) -> String? {
        guard (try? FileManager.default.attributesOfItem(atPath: path)[.type] as? FileAttributeType) == .typeRegular,
              let data = FileManager.default.contents(atPath: path)
        else { return nil }
        return String(bytes: data, encoding: .utf8)
    }

    static func paths(of change: FileChange) -> [String] {
        [change.previousPath, change.path].compactMap(\.self)
    }

    private static func unchanged(_ path: String) -> FileDiff {
        FileDiff(
            change: FileChange(path: path, previousPath: nil, status: .modified, additions: 0, deletions: 0),
            body: .noTextChanges,
            oldText: nil,
            newText: nil,
        )
    }
}

private extension Optional {
    func asyncMap<Result>(_ transform: (Wrapped) async throws(ChangeError) -> Result) async throws(ChangeError) -> Result? {
        guard let self else { return nil }
        return try await transform(self)
    }
}

extension DiffOptions {
    /// The patch on screen. `-U0` would give a patch that git apply refuses, and the settings start at 1.
    var flags: [String] {
        wholeFlags + (ignoresWhitespace ? ["-w"] : [])
    }

    /// The patch with whitespace, for the review text.
    var wholeFlags: [String] {
        ["-U\(contextLines)"]
    }
}
