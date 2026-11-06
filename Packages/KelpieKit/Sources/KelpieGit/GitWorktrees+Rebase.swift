import Foundation

extension GitWorktrees {
    private static let branchPrefix = "refs/heads/"

    /// A rebase that started on a detached HEAD writes `detached HEAD`, which names no branch.
    static func rebasedBranch(in path: String) -> String? {
        guard let gitDir = gitDir(of: path) else { return nil }
        let names = ["rebase-merge", "rebase-apply"].lazy.compactMap { try? String(contentsOfFile: "\(gitDir)/\($0)/head-name", encoding: .utf8) }
        guard let ref = names.first?.trimmingCharacters(in: .whitespacesAndNewlines), ref.hasPrefix(branchPrefix) else { return nil }
        return String(ref.dropFirst(branchPrefix.count))
    }

    /// A linked worktree's `.git` is a file that names its folder, relative under `worktree.useRelativePaths`.
    static func gitDir(of path: String) -> String? {
        let dotGit = "\(path)/.git"
        var isFolder: ObjCBool = false
        guard FileManager.default.fileExists(atPath: dotGit, isDirectory: &isFolder) else { return nil }
        if isFolder.boolValue { return dotGit }
        guard let text = try? String(contentsOfFile: dotGit, encoding: .utf8), text.hasPrefix("gitdir: ") else { return nil }
        let target = text.dropFirst("gitdir: ".count).trimmingCharacters(in: .whitespacesAndNewlines)
        return URL(fileURLWithPath: target, relativeTo: URL(fileURLWithPath: path, isDirectory: true)).standardizedFileURL.path
    }
}
