import Foundation
import KelpieCore
import Synchronization

public final class GitWorktrees: WorktreeManaging {
    public static let environmentKey = "KELPIE_WORKSPACES"

    static let readTimeout: Duration = .seconds(5)
    private static let previewTimeout: Duration = .seconds(30)
    static let fetchTimeout: Duration = .seconds(30)
    static let redirects = ["GIT_DIR", "GIT_WORK_TREE", "GIT_INDEX_FILE", "GIT_COMMON_DIR"]
    static let notRepository: Int32 = 128
    private static let landingTries = 10

    private let environment: @Sendable () async -> [String: String]

    public init(environment: @escaping @Sendable () async -> [String: String]) {
        self.environment = environment
    }

    public static func root(environment: [String: String], home: String) -> String {
        if let override = environment[environmentKey], !override.isEmpty {
            return override
        }
        return "\(home)/kelpie/workspaces"
    }

    public func list(in folder: String) async throws(WorktreeError) -> [Worktree] {
        let result = try await git(["-C", folder, "worktree", "list", "--porcelain", "-z"], timeout: Self.readTimeout)
        guard result.status != Self.notRepository else { throw .notRepository }
        guard result.status == 0 else { throw .gitFailed }
        return try await withSparseFolders(WorktreeList.parse(result.output).map { worktree in
            let path = Folder.realPath(worktree.path) ?? worktree.path
            return Worktree(
                path: path,
                head: worktree.head,
                branch: worktree.branch,
                rebasing: worktree.branch == nil ? Self.rebasedBranch(in: path) : nil,
                isPrunable: worktree.isPrunable,
                isLocked: worktree.isLocked,
            )
        }, in: folder)
    }

    public func checkout(holding file: String) async -> String? {
        let folder = (file as NSString).deletingLastPathComponent
        guard Folder.exists(folder), let result = try? await git(["-C", folder, "rev-parse", "--show-toplevel"], timeout: Self.readTimeout),
              result.status == 0 else { return nil }
        let top = result.output.trimmingCharacters(in: .newlines)
        return top.isEmpty ? nil : Folder.realPath(top) ?? top
    }

    /// A killed checkout leaves a locked half worktree behind, so the add has no timeout.
    /// The branch starts at a commit, not a ref of origin, so git gives it no upstream.
    @discardableResult
    public func add(at path: String, start: WorktreeStart, checkout: WorktreeCheckout, in folder: String) async throws(WorktreeError) -> WorktreeAddition {
        guard !FileManager.default.fileExists(atPath: path) else { throw .folderExists }
        let branch: String, chosen: String?
        switch start {
        case let .newBranch(new, base): (branch, chosen) = (new, base)
        case let .existing(existing): return try await addExisting(existing, checkout: checkout, at: path, in: folder)
        }
        let base = if let chosen { chosen } else { try await defaultBase(in: folder) }
        try await checkNewBranch(branch, in: folder)
        var fetched: Bool?
        if let name = try await baseOnOrigin(base, in: folder) { fetched = await fetch(name, in: folder) }
        guard let commit = try await commit(of: Self.ref(of: base), in: folder) else { throw .unknownBase(base) }
        try await addWorktree(at: path, start: commit, options: ["-b", branch], foldersOf: commit, checkout: checkout, in: folder)
        return WorktreeAddition(unfetched: fetched == false ? base : nil)
    }

    public func deletion(of path: String, in folder: String) async throws(WorktreeError) -> WorktreeDeletion {
        let main = try await mainBranch(in: folder).name
        guard let worktree = try await list(in: folder).first(where: { $0.path == path }) else {
            return WorktreeDeletion(path: path, isListed: false, mainBranch: main, branches: [], isDirty: false)
        }
        let exists = Folder.exists(path)
        let local = try await localBranches(in: folder)
        let names = try await WorktreeBranches.used(
            reflog: exists ? reflog(of: path) : "",
            current: worktree.branch,
            existing: Set(local.map(\.name)),
            elsewhere: Set(local.filter { $0.checkout.map { $0 != path } ?? false }.map(\.name)),
            main: main,
        )
        let bases = try await mergeBases(of: main, in: folder)
        var branches: [DeletedBranch] = []
        for name in names {
            try await branches.append(DeletedBranch(name: name, isMerged: isMerged("refs/heads/\(name)", into: bases, in: folder)))
        }
        let isDirty = exists ? try await !read(["-C", path, "status", "--porcelain"]).isEmpty : false
        let hasDetachedWork = worktree.branch == nil ? try await holdsLoneWork(worktree.head, besides: names, bases: bases, in: folder) : false
        return WorktreeDeletion(
            path: path, isListed: true, mainBranch: main, branches: branches, isDirty: isDirty, hasDetachedWork: hasDetachedWork, isLocked: worktree.isLocked,
        )
    }

    /// A killed remove leaves a half deleted folder, so it has no timeout. A branch is deleted only once its worktree is gone.
    /// Git finds the worktree to unlock by its folder, so the unlock runs before the folder moves aside.
    public func delete(at path: String, in folder: String, branches: [String], unlocking: Bool) async throws(WorktreeError) {
        if unlocking {
            let unlocked = try await git(["-C", folder, "worktree", "unlock", "--", path], timeout: Self.readTimeout)
            guard unlocked.status == 0 else { throw .gitFailed }
        }
        let aside = Self.movedAside(path)
        do throws(WorktreeError) {
            let removed = try await git(["-C", folder, "worktree", "remove", "--force", "--", path], timeout: nil)
            guard removed.status == 0 else { throw .gitFailed }
        } catch {
            if let aside {
                try? FileManager.default.moveItem(atPath: aside, toPath: path)
                Self.asides.withLock { _ = $0.remove(aside) }
            }
            throw error
        }
        if let aside { Self.erase(aside) }
        var isKept = false
        for branch in branches {
            let deleted = try await git(["-C", folder, "branch", "-D", "--", branch], timeout: Self.readTimeout)
            isKept = isKept || deleted.status != 0
        }
        if isKept { throw .branchesKept }
    }

    private static let asideMark = ".kelpie-deleting-"
    private static let asides = Mutex<Set<String>>([])

    /// Erasing a build folder takes seconds, so the folder moves aside at once and git only forgets the missing worktree.
    private static func movedAside(_ path: String) -> String? {
        let url = URL(fileURLWithPath: path)
        let aside = url.deletingLastPathComponent().appendingPathComponent(".\(url.lastPathComponent)\(asideMark)\(UUID().uuidString)").path
        guard (try? FileManager.default.moveItem(atPath: path, toPath: aside)) != nil else { return nil }
        asides.withLock { _ = $0.insert(aside) }
        return aside
    }

    /// A quit during an erase leaves its folder behind, so each erase also takes the leftovers beside it.
    /// Another deletion's folder stays, because a failed remove moves it back.
    private static func erase(_ aside: String) {
        Task.detached(priority: .background) {
            try? FileManager.default.removeItem(atPath: aside)
            asides.withLock { _ = $0.remove(aside) }
            let parent = (aside as NSString).deletingLastPathComponent
            let names = (try? FileManager.default.contentsOfDirectory(atPath: parent)) ?? []
            for leftover in names.filter({ $0.contains(asideMark) }).map({ "\(parent)/\($0)" }) {
                guard !asides.withLock({ $0.contains(leftover) }) else { continue }
                try? FileManager.default.removeItem(atPath: leftover)
            }
        }
    }

    public func fetchMain(in folder: String) async -> Bool {
        guard let main = try? await mainBranch(in: folder).name else { return false }
        return await fetch(main, in: folder)
    }

    func mainBranch(in folder: String) async throws(WorktreeError) -> (name: String, commit: String) {
        for branch in ["main", "master"] {
            let result = try await git(["-C", folder, "rev-parse", "--verify", "--quiet", "refs/heads/\(branch)^{commit}"], timeout: Self.readTimeout)
            switch result.status {
            case 0: return (branch, result.output.trimmingCharacters(in: .whitespacesAndNewlines))
            case Self.notRepository: throw .notRepository
            default: continue
            }
        }
        throw .noMainBranch
    }

    func checkNewBranch(_ branch: String, in folder: String) async throws(WorktreeError) {
        guard try await isBranchName(branch, in: folder) else { throw .invalidBranch }
        let existing = try await git(["-C", folder, "rev-parse", "--verify", "--quiet", "refs/heads/\(branch)"], timeout: Self.readTimeout)
        guard existing.status != 0 else { throw .branchExists }
        if let conflict = try await WorktreeError.conflict(creating: branch, among: localBranches(in: folder).map(\.name)) { throw conflict }
    }

    func localBranches(in folder: String) async throws(WorktreeError) -> [(name: String, checkout: String?)] {
        let output = try await read(["-C", folder, "for-each-ref", "--format=%(refname)%00%(worktreepath)", "refs/heads"])
        return output.split(separator: "\n").map { line in
            let fields = line.split(separator: "\0", maxSplits: 1, omittingEmptySubsequences: false)
            let checkout = fields.count > 1 && !fields[1].isEmpty ? String(fields[1]) : nil
            return (String(fields[0].dropFirst("refs/heads/".count)), checkout.map { Folder.realPath($0) ?? $0 })
        }
    }

    /// A worktree without a reflog still gives its current branch.
    private func reflog(of path: String) async throws(WorktreeError) -> String {
        let result = try await git(["-C", path, "reflog", "show", "--format=%gs", "HEAD"], timeout: Self.previewTimeout)
        return result.status == 0 ? result.output : ""
    }

    private func mergeBases(of main: String, in folder: String) async throws(WorktreeError) -> [String] {
        let remote = "refs/remotes/origin/\(main)"
        let hasRemote = try await git(["-C", folder, "rev-parse", "--verify", "--quiet", remote], timeout: Self.readTimeout).status == 0
        return ["refs/heads/\(main)"] + (hasRemote ? [remote] : [])
    }

    /// Merged means merging into the base, or into a commit where the base took the revision in, changes no file. A conflict counts as unmerged.
    /// Trying those commits keeps a squash merged after later commits on the base edit the same lines.
    private func isMerged(_ revision: String, into bases: [String], in folder: String) async throws(WorktreeError) -> Bool {
        for base in bases where try await mergingChangesNothing(revision, into: base, in: folder) {
            return true
        }
        var tried: Set<String> = []
        for base in bases {
            for commit in try await landings(of: revision, on: base, in: folder) {
                guard tried.insert(commit).inserted else { continue }
                if try await mergingChangesNothing(revision, into: commit, in: folder) {
                    return true
                }
            }
        }
        return false
    }

    private func mergingChangesNothing(_ revision: String, into base: String, in folder: String) async throws(WorktreeError) -> Bool {
        let merged = try await git(["-C", folder, "merge-tree", "--write-tree", base, revision], timeout: Self.previewTimeout)
        guard merged.status == 0 else { return false }
        return try await merged.output.trimmingCharacters(in: .whitespacesAndNewlines) == read(["-C", folder, "rev-parse", "\(base)^{tree}"])
    }

    /// A squash lands after the last commit of its branch and touches its files, so only the first such commits of the base are tried.
    private func landings(of revision: String, on base: String, in folder: String) async throws(WorktreeError) -> [String] {
        guard let changed = try await nulSeparated(["-C", folder, "diff", "--no-renames", "--name-only", "-z", "\(base)...\(revision)"]),
              !changed.isEmpty else { return [] }
        let files = Set(changed)
        let since = try await read(["-C", folder, "log", "-1", "--format=%ct", revision])
        guard let log = try await nulSeparated([
            "-C", folder, "log", "-z", "--first-parent", "--reverse", "--since=@\(since)", "--format=%x00%H", "--name-only", base, "^\(revision)",
        ]) else { return [] }
        var landings: [String] = []
        var commit: Substring?
        var isCommitNext = false
        for field in log where landings.count < Self.landingTries {
            if field.isEmpty {
                isCommitNext = true
            } else if isCommitNext {
                commit = field
                isCommitNext = false
            } else if let touching = commit, files.contains(field.trimmingPrefix("\n")) {
                landings.append(String(touching))
                commit = nil
            }
        }
        return landings
    }

    /// Names in git output can hold any byte but NUL, so these reads are never trimmed. Unrelated histories have no three-dot diff and give nil.
    private func nulSeparated(_ arguments: [String]) async throws(WorktreeError) -> [Substring]? {
        let result = try await git(arguments, timeout: Self.previewTimeout)
        guard result.status == 0 else { return nil }
        return result.output.split(separator: "\0", omittingEmptySubsequences: false).dropLast()
    }

    /// A detached HEAD keeps its commits after the delete only while a surviving branch or a base holds them.
    private func holdsLoneWork(_ head: String, besides deleted: [String], bases: [String], in folder: String) async throws(WorktreeError) -> Bool {
        let holders = try await read(["-C", folder, "for-each-ref", "--contains", head, "--format=%(refname)", "refs/heads"])
        let kept = holders.split(separator: "\n").map { String($0.dropFirst("refs/heads/".count)) }.filter { !deleted.contains($0) }
        guard kept.isEmpty else { return false }
        return try await !isMerged(head, into: bases, in: folder)
    }

    func read(_ arguments: [String]) async throws(WorktreeError) -> String {
        let result = try await git(arguments, timeout: Self.previewTimeout)
        guard result.status == 0 else { throw .gitFailed }
        return result.output.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    func git(_ arguments: [String], timeout: Duration?) async throws(WorktreeError) -> GitResult {
        var variables = await environment()
        for name in Self.redirects {
            variables[name] = nil
        }
        variables["GIT_TERMINAL_PROMPT"] = "0"
        let command = arguments[2]
        let result: GitResult
        do {
            result = try await GitProcess.run(arguments, environment: variables, timeout: timeout)
        } catch {
            Log.git.error("git \(command, privacy: .public) did not start: \(String(describing: error), privacy: .private)")
            throw .gitFailed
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

struct GitResult {
    let status: Int32
    let output: String
    /// Stdout as git wrote it, for output that may not be UTF-8.
    let data: Data
    let errors: String
    let timedOut: Bool
}

enum GitProcess {
    static func run(
        _ arguments: [String],
        tool: String = "git",
        environment: [String: String],
        timeout: Duration?,
        input: Data? = nil,
    ) async throws -> GitResult {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/env")
        process.arguments = [tool] + arguments
        process.environment = environment
        let feed = input.map { _ in Pipe() }
        process.standardInput = feed ?? FileHandle.nullDevice
        let output = Pipe()
        let errors = Pipe()
        process.standardOutput = output
        process.standardError = errors
        let (exits, exited) = AsyncStream.makeStream(of: Int32.self)
        process.terminationHandler = { finished in
            exited.yield(finished.terminationStatus)
            exited.finish()
        }
        try process.run()
        if let feed, let input {
            let writer = feed.fileHandleForWriting
            // Git may exit before it reads, and a write to the closed pipe must fail instead of killing Kelpie.
            _ = fcntl(writer.fileDescriptor, F_SETNOSIGPIPE, 1)
            DispatchQueue.global().async {
                try? writer.write(contentsOf: input)
                try? writer.close()
            }
        }

        let pid = process.processIdentifier
        let watchdog = timeout.map { timeout in
            Task { () -> Bool in
                guard await (try? Task.sleep(for: timeout)) != nil else { return false }
                kill(pid, SIGKILL)
                return true
            }
        }
        async let outputData = readToEnd(output.fileHandleForReading)
        async let errorData = readToEnd(errors.fileHandleForReading)
        let (out, err) = await (outputData, errorData)
        var status: Int32 = -1
        for await code in exits {
            status = code
        }
        watchdog?.cancel()
        return await GitResult(
            status: status,
            output: String(bytes: out, encoding: .utf8) ?? "",
            data: out,
            errors: String(bytes: err, encoding: .utf8) ?? "",
            timedOut: watchdog?.value ?? false,
        )
    }

    /// Pipes are read on a dispatch thread, because a long checkout would block a cooperative thread.
    private static func readToEnd(_ handle: FileHandle) async -> Data {
        await withCheckedContinuation { continuation in
            DispatchQueue.global().async {
                continuation.resume(returning: handle.readDataToEndOfFile())
            }
        }
    }
}
