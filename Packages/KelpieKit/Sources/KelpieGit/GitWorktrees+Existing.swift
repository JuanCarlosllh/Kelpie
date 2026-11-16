import Foundation
import KelpieCore

extension GitWorktrees {
    /// A branch of origin with a local branch of the same name opens the local one, which may differ from origin.
    func addExisting(_ branch: String, at path: String, in folder: String) async throws(WorktreeError) -> WorktreeAddition {
        let isOnOrigin = branch.hasPrefix("origin/")
        let local = isOnOrigin ? String(branch.dropFirst("origin/".count)) : branch
        let format = try await git(["-C", folder, "check-ref-format", "refs/heads/\(local)"], timeout: Self.readTimeout)
        guard format.status == 0, !local.hasPrefix("-"), local != "HEAD" else { throw .unknownBranch(branch) }
        if let listed = try await localBranches(in: folder).first(where: { $0.name == local }) {
            if let checkout = listed.checkout { throw .checkedOut(branch: local, worktree: checkout) }
            try Self.createParent(of: path)
            guard try await git(["-C", folder, "worktree", "add", "--", path, local], timeout: nil).status == 0 else { throw .gitFailed }
            return WorktreeAddition()
        }
        guard isOnOrigin else { throw .unknownBranch(branch) }
        let fetched = await fetch(local, in: folder)
        guard try await commit(of: "refs/remotes/\(branch)", in: folder) != nil else { throw .unknownBranch(branch) }
        try await checkNewBranch(local, in: folder)
        try Self.createParent(of: path)
        let result = try await git(["-C", folder, "worktree", "add", "--track", "-b", local, "--", path, branch], timeout: nil)
        guard result.status == 0 else { throw .gitFailed }
        return WorktreeAddition(unfetched: fetched ? nil : branch)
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
