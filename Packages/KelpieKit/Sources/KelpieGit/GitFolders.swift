import Foundation
import KelpieCore

/// Lists a folder for the file tree and flags what git ignores. The git folder itself is always hidden.
public struct GitFolders: FolderReading {
    private static let hidden: Set<String> = [".git", ".DS_Store"]
    private static let timeout: Duration = .seconds(5)

    private let environment: @Sendable () async -> [String: String]

    public init(environment: @escaping @Sendable () async -> [String: String]) {
        self.environment = environment
    }

    public func entries(of folder: String) async -> [FolderEntry] {
        guard let names = try? FileManager.default.contentsOfDirectory(atPath: folder) else { return [] }
        let entries = names.filter { !Self.hidden.contains($0) }.map { name in
            FolderEntry(name: name, path: "\(folder)/\(name)", isFolder: Folder.exists("\(folder)/\(name)"))
        }
        let ignored = await ignored(entries, in: folder)
        return entries.map { FolderEntry(name: $0.name, path: $0.path, isFolder: $0.isFolder, isIgnored: ignored.contains($0.path)) }
    }

    /// A folder is asked with a trailing slash, so patterns such as `build/` match it. Exit 1 means nothing is ignored, and 128 means no repository.
    private func ignored(_ entries: [FolderEntry], in folder: String) async -> Set<String> {
        guard !entries.isEmpty else { return [] }
        var variables = await environment()
        for name in GitWorktrees.redirects {
            variables[name] = nil
        }
        variables["GIT_TERMINAL_PROMPT"] = "0"
        let input = Data(entries.map { $0.isFolder ? "\($0.path)/" : $0.path }.joined(separator: "\0").utf8)
        let result: GitResult
        do {
            result = try await GitProcess.run(["-C", folder, "check-ignore", "-z", "--stdin"], environment: variables, timeout: Self.timeout, input: input)
        } catch {
            Log.git.error("git check-ignore did not start: \(String(describing: error), privacy: .private)")
            return []
        }
        guard result.status == 0 else { return [] }
        return Set(result.output.split(separator: "\0").map { $0.hasSuffix("/") ? String($0.dropLast()) : String($0) })
    }
}
