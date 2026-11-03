import Foundation
import KelpieCore

extension GitChanges {
    private static let reviewFlags = ["--no-ext-diff", "--no-color", "--no-textconv", "--no-relative", "-M", "--no-abbrev", "-z"]
    private static let commitCommand = ["diff-tree", "-r", "--root", "--no-commit-id"]

    /// The list, the sizes, one patch and the old texts: the same processes for 2 files as for 500.
    public func review(of target: DiffTarget) async throws(ChangeError) -> ScopeReview {
        let repository = try await repository(of: target.root)
        let root = repository.root
        guard let head = try await currentHead(in: root) else { throw .noCommits }
        if case let .commit(hash) = target.scope {
            guard hash.count >= 7, hash.count <= 64, hash.allSatisfy(\.isHexDigit),
                  try await isAncestor(hash, of: head, in: root)
            else { throw .notOnBranch }
            return try await review(Self.commitCommand, from: hash, root: root, index: nil, status: GitStatus())
        }
        let index = try Self.reviewIndex(copying: repository.index)
        defer { try? FileManager.default.removeItem(atPath: index) }
        var start = head
        if target.scope == .branch, let base = try await base(of: head, in: root) { start = base.mergeBase }
        let status = try await GitChangeOutput.status(output(root, ["status", "--porcelain=v2", "-z", "--untracked-files=all"], index: index))
        if !status.untracked.isEmpty { await markIntentToAdd(status.untracked, root: root, index: index) }
        return try await review(["diff"], from: start, root: root, index: index, status: status)
    }

    /// A repository without an index file reads against an empty one of its own, so the real one is never created.
    private static func reviewIndex(copying index: String) throws(ChangeError) -> String {
        if let copy = copy(index: index) { return copy }
        guard !FileManager.default.fileExists(atPath: index) else { throw .failed }
        return (NSTemporaryDirectory() as NSString).appendingPathComponent("kelpie-index-\(UUID().uuidString)")
    }

    /// Only ever on the private copy. A file deleted since `status` fails the call, and the next read shows the folder as it settled.
    private func markIntentToAdd(_ paths: [String], root: String, index: String) async {
        let input = Data(paths.joined(separator: "\0").utf8)
        let result = try? await git(["-C", root, "add", "--intent-to-add", "--pathspec-from-file=-", "--pathspec-file-nul"], index: index, input: input)
        if result?.status != 0 { Log.git.info("git add --intent-to-add failed, so untracked files miss this read") }
    }

    /// A commit has no index and takes both texts from its blobs. A live scope takes the new text from the disk.
    private func review(_ command: [String], from revision: String, root: String, index: String?, status: GitStatus) async throws(ChangeError) -> ScopeReview {
        let isLive = index != nil
        let listed = try await GitChangeOutput.listed(output(root, command + Self.listFlags + ["--no-abbrev", revision, "--"], index: index))
            .sorted { $0.change.path < $1.change.path }
        let sizes = try await GitChangeOutput.sizes(catFile("--batch-check", ids: listed.flatMap { [$0.oldBlob, isLive ? nil : $0.newBlob] }, root: root))
        let (choices, more) = ReviewBudget.choose(sides: listed.map { item in
            guard item.change.additions != nil else { return nil }
            let new = isLive ? Self.diskSize(of: "\(root)/\(item.change.path)") : item.newBlob.flatMap { sizes[$0] }
            return (old: item.oldBlob.flatMap { sizes[$0] } ?? 0, new: new ?? 0)
        })
        let chosen = zip(listed, choices).filter { $0.1 == .load }.map(\.0)
        let chunks = try await patches(of: chosen, command: command, from: revision, root: root, index: index)
        var bodies: [DiffBody] = []
        for (item, choice) in zip(listed, choices) {
            try bodies.append(Self.body(choice, chunk: chunks[item.change.path]))
        }
        let shown = zip(listed, bodies).filter { if case .hunks = $0.1 { true } else { false } }.map(\.0)
        let texts = try await GitChangeOutput.blobs(catFile("--batch", ids: shown.flatMap { [$0.oldBlob, isLive ? nil : $0.newBlob] }, root: root))
        let files = zip(listed, bodies).map { item, body -> FileDiff in
            let hasHunks = if case .hunks = body { true } else { false }
            let text = { (id: String?) in id.flatMap { texts[$0] }.flatMap { String(bytes: $0, encoding: .utf8) } }
            return FileDiff(
                change: Self.marked(item.change, status: status),
                body: body,
                oldText: hasHunks ? text(item.oldBlob) : nil,
                newText: hasHunks ? (isLive ? Self.worktreeText("\(root)/\(item.change.path)") : text(item.newBlob)) : nil,
            )
        }
        return ScopeReview(files: files, more: more)
    }

    private func patches(
        of chosen: [ListedChange],
        command: [String],
        from revision: String,
        root: String,
        index: String?,
    ) async throws(ChangeError) -> [String: Data] {
        guard !chosen.isEmpty else { return [:] }
        let paths = chosen.flatMap { Self.paths(of: $0.change) }
        let data = try await output(root, command + Self.reviewFlags + ["--raw", "-p", revision, "--"] + paths, index: index)
        guard let pairs = GitChangeOutput.review(data) else {
            Log.git.error("git printed a review whose records and patches do not pair")
            throw .failed
        }
        return Dictionary(pairs.map { ($0.record.change.path, $0.chunk) }) { first, _ in first }
    }

    /// `cat-file` with ids on stdin, so any number of blobs costs one process.
    private func catFile(_ mode: String, ids: [String?], root: String) async throws(ChangeError) -> Data {
        let unique = Array(Set(ids.compactMap(\.self)))
        guard !unique.isEmpty else { return Data() }
        let result = try await git(["-C", root, "cat-file", mode], input: Data(unique.map { $0 + "\n" }.joined().utf8))
        guard result.status == 0 else { throw .failed }
        return result.data
    }

    private static func body(_ choice: ReviewChoice, chunk: Data?) throws(ChangeError) -> DiffBody {
        switch choice {
        case .tooLarge: return .tooLarge
        case .leftOut: return .leftOut
        case .load:
            guard let chunk else { return .noTextChanges }
            guard let text = String(bytes: chunk, encoding: .utf8) else { return .notUTF8 }
            do {
                return try PatchParser.body(ofGitDiff: text)
            } catch {
                Log.git.error("git printed a review patch that does not parse: \(String(describing: error), privacy: .private)")
                throw .failed
            }
        }
    }

    /// The diff lists an untracked file as added, and a conflicted one as modified.
    private static func marked(_ change: FileChange, status: GitStatus) -> FileChange {
        let marked: ChangeStatus? = status.untracked.contains(change.path) ? .untracked : status.conflicted.contains(change.path) ? .conflicted : nil
        guard let marked else { return change }
        return FileChange(path: change.path, previousPath: change.previousPath, status: marked, additions: change.additions, deletions: change.deletions)
    }

    private static func diskSize(of path: String) -> Int? {
        (try? FileManager.default.attributesOfItem(atPath: path)[.size] as? Int) ?? nil
    }
}
