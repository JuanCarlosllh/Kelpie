import Foundation
import KelpieCore

/// Reads only, on a private copy of the index: `git diff` rewrote the real one now and then despite `--no-optional-locks`.
public final class GitChanges: ChangeReading {
    public static let commitLimit = 200
    static let untrackedLimit = 500
    static let fileLimit = 8 << 20
    private static let timeout: Duration = .seconds(10)
    private static let notRepository: Int32 = 128
    static let pinned = [
        "--no-optional-locks",
        "--literal-pathspecs",
        "-c",
        "core.quotePath=false",
        "-c",
        "log.showSignature=false",
        "-c",
        "color.ui=never",
    ]
    static let listFlags = ["--no-ext-diff", "--no-color", "--no-textconv", "--no-relative", "-M", "--raw", "--numstat", "-z"]

    struct Repository {
        let root: String
        let index: String
        let gitDir: String
    }

    private let environment: @Sendable () async -> [String: String]

    public init(environment: @escaping @Sendable () async -> [String: String]) {
        self.environment = environment
    }

    public func changes(in folder: String) async throws(ChangeError) -> SpaceChanges {
        let repository = try await repository(of: folder)
        return try await Self.settled { () async throws(ChangeError) -> SpaceChanges in
            try await self.read(repository)
        } head: { () async throws(ChangeError) -> String? in
            try await self.currentHead(in: repository.root)
        }
    }

    /// Reads again once when HEAD moved during the read, so the lists and their head belong together.
    static func settled(
        _ read: () async throws(ChangeError) -> SpaceChanges,
        head: () async throws(ChangeError) -> String?,
    ) async throws(ChangeError) -> SpaceChanges {
        let first = try await read()
        guard try await head() != first.head else { return first }
        return try await read()
    }

    public func folders(of folder: String) async throws(ChangeError) -> RepositoryFolders {
        let result = try await git(["-C", folder, "rev-parse", "--show-toplevel", "--absolute-git-dir"])
        guard result.status == 0 else { throw result.status == Self.notRepository ? .notRepository : .failed }
        let lines = result.output.split(separator: "\n").map(String.init)
        guard lines.count == 2 else { throw .failed }
        return RepositoryFolders(root: lines[0], gitDir: lines[1])
    }

    /// `check-ignore` refuses `--literal-pathspecs`, and reads its stdin as paths anyway.
    public func ignored(_ paths: [String], in root: String) async -> Set<String> {
        let input = Data(paths.joined(separator: "\0").utf8)
        let options = Self.pinned.filter { $0 != "--literal-pathspecs" }
        guard let result = try? await git(["-C", root, "check-ignore", "-z", "--stdin"], input: input, options: options), result.status == 0 else { return [] }
        return Set(result.data.split(separator: 0).compactMap { String(bytes: $0, encoding: .utf8) })
    }

    /// Copied for each read, because a commit between two reads changes which files are untracked.
    private func read(_ repository: Repository) async throws(ChangeError) -> SpaceChanges {
        let root = repository.root
        let index = Self.copy(index: repository.index)
        defer { if let index { try? FileManager.default.removeItem(atPath: index) } }
        let status = try await GitChangeOutput.status(output(root, ["status", "--porcelain=v2", "--branch", "-z", "--untracked-files=all"], index: index))
        guard let head = status.head else { throw .noCommits }
        let untracked = Self.untracked(status.untracked, in: root)
        let worktree = try await output(root, ["diff"] + Self.listFlags + [head, "--"], index: index)
        let conflicted = Set(status.conflicted)
        let tracked = GitChangeOutput.diff(worktree).map { change in
            conflicted.contains(change.path)
                ? FileChange(
                    path: change.path,
                    previousPath: change.previousPath,
                    status: .conflicted,
                    additions: change.additions,
                    deletions: change.deletions,
                )
                : change
        }
        let uncommitted = Self.sorted(tracked + untracked)
        guard let base = try await base(of: head, in: root) else {
            return SpaceChanges(
                head: head,
                branch: status.branch,
                base: nil,
                uncommitted: uncommitted,
                commits: [],
                commitCount: 0,
                branchFiles: uncommitted,
                operation: Self.operation(in: repository.gitDir),
            )
        }
        let range = "\(base.mergeBase)..\(head)"
        let branch = try await output(root, ["diff"] + Self.listFlags + [base.mergeBase, "--"], index: index)
        let branchFiles = Self.sorted(GitChangeOutput.diff(branch) + untracked)
        let format = "--format=%x1e%H%x1f%an%x1f%at%x1f%P%x1f%s"
        let commits = try await GitChangeOutput.log(output(root, ["log", "--max-count=\(Self.commitLimit)", format] + Self.listFlags + [range, "--"]))
        let count = try await Int(text(root, ["rev-list", "--count", range, "--"])) ?? commits.count
        return SpaceChanges(
            head: head,
            branch: status.branch,
            base: base,
            uncommitted: uncommitted,
            commits: commits,
            commitCount: count,
            branchFiles: branchFiles,
            operation: Self.operation(in: repository.gitDir),
        )
    }

    /// The files git leaves in the worktree's own git folder while a command waits for the user.
    static func operation(in gitDir: String) -> GitOperation? {
        let markers: [(String, GitOperation)] = [
            ("rebase-merge", .rebase), ("rebase-apply", .rebase), ("MERGE_HEAD", .merge),
            ("CHERRY_PICK_HEAD", .cherryPick), ("REVERT_HEAD", .revert), ("BISECT_LOG", .bisect),
        ]
        return markers.first { FileManager.default.fileExists(atPath: "\(gitDir)/\($0.0)") }?.1
    }

    /// `main` or `master`, or its `origin/` copy when that holds more of the branch, as after merging a fresh `origin/main`.
    func base(of head: String, in root: String) async throws(ChangeError) -> ChangeBase? {
        for name in ["main", "master"] where try await verifies("refs/heads/\(name)", in: root) {
            guard let local = try await mergeBase(head, "refs/heads/\(name)", in: root) else { return nil }
            let remote = "refs/remotes/origin/\(name)"
            guard try await verifies(remote, in: root),
                  let upstream = try await mergeBase(head, remote, in: root),
                  upstream != local,
                  try await isAncestor(local, of: upstream, in: root)
            else { return ChangeBase(name: name, mergeBase: local) }
            return ChangeBase(name: "origin/\(name)", mergeBase: upstream)
        }
        return nil
    }

    /// git gives the index relative to `folder`, or absolute in a linked worktree.
    func repository(of folder: String) async throws(ChangeError) -> Repository {
        let result = try await git(["-C", folder, "rev-parse", "--show-toplevel", "--git-path", "index", "--absolute-git-dir"])
        guard result.status == 0 else { throw result.status == Self.notRepository ? .notRepository : .failed }
        let lines = result.output.split(separator: "\n").map(String.init)
        guard lines.count == 3 else { throw .failed }
        let index = lines[1].hasPrefix("/") ? lines[1] : ((folder as NSString).appendingPathComponent(lines[1]) as NSString).standardizingPath
        return Repository(root: lines[0], index: index, gitDir: lines[2])
    }

    /// Nil before the first `git add`, when there is no index to refresh.
    /// Bytes, not `copyItem`: FSEvents reports an APFS clone as a change to the real index.
    /// The date stays, because git checks by content only entries as new as the index, and a newer copy hid same-second edits.
    static func copy(index: String) -> String? {
        let copy = (NSTemporaryDirectory() as NSString).appendingPathComponent("kelpie-index-\(UUID().uuidString)")
        let files = FileManager.default
        guard let data = files.contents(atPath: index),
              let modified = try? files.attributesOfItem(atPath: index)[.modificationDate] as? Date,
              files.createFile(atPath: copy, contents: data)
        else { return nil }
        guard (try? files.setAttributes([.modificationDate: modified], ofItemAtPath: copy)) != nil else {
            try? files.removeItem(atPath: copy)
            return nil
        }
        return copy
    }

    func currentHead(in root: String) async throws(ChangeError) -> String? {
        let result = try await git(["-C", root, "rev-parse", "--verify", "--quiet", "HEAD"])
        return result.status == 0 ? result.output.trimmingCharacters(in: .newlines) : nil
    }

    func verifies(_ ref: String, in root: String) async throws(ChangeError) -> Bool {
        try await git(["-C", root, "rev-parse", "--verify", "--quiet", "\(ref)^{commit}"]).status == 0
    }

    /// Nil for unrelated histories.
    func mergeBase(_ head: String, _ ref: String, in root: String) async throws(ChangeError) -> String? {
        let result = try await git(["-C", root, "merge-base", head, ref])
        return result.status == 0 ? result.output.trimmingCharacters(in: .newlines) : nil
    }

    func isAncestor(_ commit: String, of descendant: String, in root: String) async throws(ChangeError) -> Bool {
        try await git(["-C", root, "merge-base", "--is-ancestor", commit, descendant]).status == 0
    }

    private static func sorted(_ changes: [FileChange]) -> [FileChange] {
        changes.sorted { $0.path < $1.path }
    }

    private static func untracked(_ paths: [String], in root: String) -> [FileChange] {
        paths.enumerated().map { index, path in
            let lines = index < untrackedLimit ? lineCount(of: "\(root)/\(path)") : nil
            return FileChange(path: path, previousPath: nil, status: .untracked, additions: lines, deletions: lines.map { _ in 0 })
        }
    }

    /// Nil for a link, which may point anywhere on the disk, for a binary or oversized file, and for one deleted meanwhile.
    static func lineCount(of path: String) -> Int? {
        guard let attributes = try? FileManager.default.attributesOfItem(atPath: path),
              attributes[.type] as? FileAttributeType == .typeRegular,
              let size = attributes[.size] as? Int, size <= fileLimit,
              let data = FileManager.default.contents(atPath: path),
              !data.prefix(8192).contains(0)
        else { return nil }
        let newlines = data.reduce(0) { $1 == 0x0A ? $0 + 1 : $0 }
        return data.isEmpty || data.last == 0x0A ? newlines : newlines + 1
    }

    func output(_ root: String, _ arguments: [String], index: String? = nil) async throws(ChangeError) -> Data {
        let result = try await git(["-C", root] + arguments, index: index)
        guard result.status == 0 else { throw .failed }
        return result.data
    }

    func text(_ root: String, _ arguments: [String]) async throws(ChangeError) -> String {
        try await (String(bytes: output(root, arguments), encoding: .utf8) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Takes `-C <folder>` first, so the subcommand is the third argument.
    func git(_ arguments: [String], index: String? = nil, input: Data? = nil, options: [String] = pinned) async throws(ChangeError) -> ToolResult {
        var variables = await environment()
        for name in GitWorktrees.redirects {
            variables[name] = nil
        }
        variables["GIT_INDEX_FILE"] = index
        variables["GIT_TERMINAL_PROMPT"] = "0"
        let command = arguments[2]
        let result: ToolResult
        do {
            result = try await ToolProcess.run(options + arguments, tool: "git", environment: variables, timeout: Self.timeout, input: input)
        } catch {
            Log.git.error("git \(command, privacy: .public) did not start: \(String(describing: error), privacy: .private)")
            throw .failed
        }
        if result.timedOut {
            Log.git.error("git \(command, privacy: .public) timed out")
            throw .timedOut
        }
        if result.status != 0 {
            Log.git.info("git \(command, privacy: .public) exited \(result.status, privacy: .public): \(result.errors, privacy: .private)")
        }
        return result
    }
}
