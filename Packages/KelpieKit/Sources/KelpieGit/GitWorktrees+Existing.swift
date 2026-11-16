import Foundation
import KelpieCore

extension GitWorktrees {
    /// A branch of origin with a local branch of the same name opens the local one, which may differ from origin.
    func addExisting(_ branch: String, checkout: WorktreeCheckout, at path: String, in folder: String) async throws(WorktreeError) -> WorktreeAddition {
        let isOnOrigin = branch.hasPrefix("origin/")
        let local = isOnOrigin ? String(branch.dropFirst("origin/".count)) : branch
        guard try await isBranchName(local, in: folder) else { throw .unknownBranch(branch) }
        if let listed = try await localBranches(in: folder).first(where: { $0.name == local }) {
            if let elsewhere = listed.checkout { throw .checkedOut(branch: local, worktree: elsewhere) }
            try await addWorktree(at: path, start: local, foldersOf: "refs/heads/\(local)", checkout: checkout, in: folder)
            return try await WorktreeAddition(opened: isOnOrigin ? difference(of: local, in: folder) : nil)
        }
        guard isOnOrigin else { throw .unknownBranch(branch) }
        let fetched = await fetch(local, in: folder)
        guard try await commit(of: "refs/remotes/\(branch)", in: folder) != nil else { throw .unknownBranch(branch) }
        try await checkNewBranch(local, in: folder)
        let options = ["--track", "-b", local]
        try await addWorktree(at: path, start: branch, options: options, foldersOf: "refs/remotes/\(branch)", checkout: checkout, in: folder)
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
}
