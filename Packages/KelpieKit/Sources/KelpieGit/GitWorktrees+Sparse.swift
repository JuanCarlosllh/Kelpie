import Foundation
import KelpieCore

extension GitWorktrees {
    /// A base or parent that is not there has no folders, because the list only feeds suggestions.
    public func folders(of base: String, under parent: String, in folder: String) async throws(WorktreeError) -> [String] {
        let trimmed = parent.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        let path = trimmed.isEmpty ? [] : ["--", "\(trimmed)/"]
        let result = try await git(
            ["-C", folder, "ls-tree", "-d", "-z", "--name-only", "--full-tree", "\(Self.ref(of: base))^{tree}"] + path, timeout: Self.readTimeout,
        )
        guard result.status == 0 else { return [] }
        return result.output.split(separator: "\0").map(String.init)
    }

    static func addOptions(for checkout: WorktreeCheckout) -> [String] {
        checkout == .full ? [] : ["--no-checkout"]
    }

    /// Only core.sparseCheckout makes a checkout sparse, so a repository that never set it costs one read.
    func withSparseFolders(_ worktrees: [Worktree], in folder: String) async throws(WorktreeError) -> [Worktree] {
        let pattern = #"^(extensions\.worktreeconfig|core\.sparsecheckout)$"#
        guard try await git(["-C", folder, "config", "--get-regexp", pattern], timeout: Self.readTimeout).status == 0 else { return worktrees }
        var listed: [Worktree] = []
        for worktree in worktrees {
            let folders = try await sparseFolders(of: worktree.path)
            listed.append(Worktree(
                path: worktree.path, head: worktree.head, branch: worktree.branch, rebasing: worktree.rebasing,
                isPrunable: worktree.isPrunable, isLocked: worktree.isLocked, sparseFolders: folders,
            ))
        }
        return listed
    }

    private func sparseFolders(of path: String) async throws(WorktreeError) -> [String]? {
        guard Folder.exists(path) else { return nil }
        let result = try await git(["-C", path, "-c", "core.quotePath=false", "sparse-checkout", "list"], timeout: Self.readTimeout)
        guard result.status == 0 else { return nil }
        return result.output.split(separator: "\n").map(String.init)
    }

    func checkFolders(of checkout: WorktreeCheckout, at commit: String, in folder: String) async throws(WorktreeError) {
        guard case let .sparse(folders) = checkout else { return }
        for name in folders {
            let type = try await git(["-C", folder, "cat-file", "-t", "\(commit):\(name)"], timeout: Self.readTimeout)
            guard type.status == 0, type.output.trimmingCharacters(in: .whitespacesAndNewlines) == "tree" else { throw .unknownFolder(name) }
        }
    }

    /// The sparse settings go to the new worktree's own config, so the base and other worktrees keep every file.
    func checkOut(_ checkout: WorktreeCheckout, at path: String) async throws(WorktreeError) {
        guard case let .sparse(folders) = checkout else { return }
        let set = try await git(["-C", path, "sparse-checkout", "set", "--cone", "--"] + folders, timeout: nil)
        guard set.status == 0 else { throw .gitFailed }
        let checkedOut = try await git(["-C", path, "checkout", "--quiet"], timeout: nil)
        guard checkedOut.status == 0 else { throw .gitFailed }
    }
}
