import Foundation
import KelpieCore

extension GitWorktrees {
    /// A branch of origin with a local branch of the same name opens the local one, which may differ from origin.
    func addExisting(_ branch: String, checkout: WorktreeCheckout, at path: String, in folder: String) async throws(WorktreeError) -> WorktreeAddition {
        let isOnOrigin = branch.hasPrefix("origin/")
        let local = isOnOrigin ? String(branch.dropFirst("origin/".count)) : branch
        let format = try await git(["-C", folder, "check-ref-format", "refs/heads/\(local)"], timeout: Self.readTimeout)
        guard format.status == 0, !local.hasPrefix("-"), local != "HEAD" else { throw .unknownBranch(branch) }
        if let listed = try await localBranches(in: folder).first(where: { $0.name == local }) {
            if let elsewhere = listed.checkout { throw .checkedOut(branch: local, worktree: elsewhere) }
            try await checkFolders(of: checkout, at: "refs/heads/\(local)", in: folder)
            try Self.createParent(of: path)
            let added = try await git(["-C", folder, "worktree", "add"] + Self.addOptions(for: checkout) + ["--", path, local], timeout: nil)
            guard added.status == 0 else { throw .gitFailed }
            try await checkOut(checkout, at: path)
            return try await WorktreeAddition(opened: isOnOrigin ? difference(of: local, in: folder) : nil)
        }
        guard isOnOrigin else { throw .unknownBranch(branch) }
        let fetched = await fetch(local, in: folder)
        guard try await commit(of: "refs/remotes/\(branch)", in: folder) != nil else { throw .unknownBranch(branch) }
        try await checkNewBranch(local, in: folder)
        try await checkFolders(of: checkout, at: "refs/remotes/\(branch)", in: folder)
        try Self.createParent(of: path)
        let options = Self.addOptions(for: checkout) + ["--track", "-b", local]
        let result = try await git(["-C", folder, "worktree", "add"] + options + ["--", path, branch], timeout: nil)
        guard result.status == 0 else { throw .gitFailed }
        try await checkOut(checkout, at: path)
        return WorktreeAddition(unfetched: fetched ? nil : branch)
    }

    /// Nil when the branches hold the same commit, or origin has no such branch.
    private func difference(of local: String, in folder: String) async throws(WorktreeError) -> LocalBranchDifference? {
        let range = "refs/heads/\(local)...refs/remotes/origin/\(local)"
        let counted = try await git(["-C", folder, "rev-list", "--left-right", "--count", range, "--"], timeout: Self.readTimeout)
        let counts = counted.output.split(whereSeparator: \.isWhitespace).compactMap { Int($0) }
        guard counted.status == 0, counts.count == 2, counts != [0, 0] else { return nil }
        return LocalBranchDifference(branch: local, ahead: counts[0], behind: counts[1])
    }

    static func createParent(of path: String) throws(WorktreeError) {
        do {
            try FileManager.default.createDirectory(atPath: (path as NSString).deletingLastPathComponent, withIntermediateDirectories: true)
        } catch {
            Log.git.error("worktree parent not created: \(String(describing: error), privacy: .private)")
            throw .folderNotCreated
        }
    }
}
