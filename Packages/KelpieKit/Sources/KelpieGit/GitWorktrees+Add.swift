import Foundation
import KelpieCore

extension GitWorktrees {
    /// The folders are checked before the parent is made, so a refused checkout leaves no folder behind.
    func addWorktree(
        at path: String, start: String, options: [String] = [], foldersOf ref: String, checkout: WorktreeCheckout, in folder: String,
    ) async throws(WorktreeError) {
        try await checkFolders(of: checkout, at: ref, in: folder)
        try Self.createParent(of: path)
        let lazily = checkout == .full ? [] : ["--no-checkout"]
        let added = try await git(["-C", folder, "worktree", "add"] + lazily + options + ["--", path, start], timeout: nil)
        guard added.status == 0 else { throw .gitFailed }
        try await checkOut(checkout, at: path)
    }

    /// git branch also refuses a leading dash and HEAD, which check-ref-format accepts.
    func isBranchName(_ name: String, in folder: String) async throws(WorktreeError) -> Bool {
        guard !name.hasPrefix("-"), name != "HEAD" else { return false }
        return try await git(["-C", folder, "check-ref-format", "refs/heads/\(name)"], timeout: Self.readTimeout).status == 0
    }

    private static func createParent(of path: String) throws(WorktreeError) {
        do {
            try FileManager.default.createDirectory(atPath: (path as NSString).deletingLastPathComponent, withIntermediateDirectories: true)
        } catch {
            Log.git.error("worktree parent not created: \(String(describing: error), privacy: .private)")
            throw .folderNotCreated
        }
    }
}
