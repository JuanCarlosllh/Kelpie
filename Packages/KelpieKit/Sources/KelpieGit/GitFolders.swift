import Foundation
import KelpieCore

/// Lists a folder for the file tree and flags what git ignores. The git folder itself is always hidden.
public struct GitFolders: FolderReading {
    private static let hidden: Set<String> = [".git", ".DS_Store"]
    private static let timeout: Duration = .seconds(5)
    private static let listingTimeout: Duration = .seconds(10)
    static let fileLimit = 200_000

    private let environment: @Sendable () async -> [String: String]

    public init(environment: @escaping @Sendable () async -> [String: String]) {
        self.environment = environment
    }

    public func entries(of folder: String) async -> [FolderEntry] {
        guard let names = try? FileManager.default.contentsOfDirectory(atPath: folder) else { return [] }
        let entries = names.filter { !Self.hidden.contains($0) }.map { name in
            let path = "\(folder)/\(name)"
            let isFolder = Folder.exists(path)
            return FolderEntry(name: name, path: path, isFolder: isFolder, isEmpty: isFolder && Folder.holdsNothing(path, besides: Self.hidden))
        }
        let ignored = await ignored(entries, in: folder)
        return entries.map {
            FolderEntry(name: $0.name, path: $0.path, isFolder: $0.isFolder, isIgnored: ignored.contains($0.path), isEmpty: $0.isEmpty)
        }
    }

    public func files(under root: String, includingIgnored: Bool) async -> FileListing {
        await files(under: root, includingIgnored: includingIgnored, limit: Self.fileLimit)
    }

    /// `ls-files --cached` keeps files deleted from the worktree, so those are subtracted. Outside a repository the folder is walked.
    func files(under root: String, includingIgnored: Bool, limit: Int) async -> FileListing {
        let variables = await gitVariables()
        guard let visible = await listed(["ls-files", "-z", "--cached", "--others", "--exclude-standard"], in: root, variables) else {
            return Self.walk(root, limit: limit)
        }
        let deleted = await Set(listed(["ls-files", "-z", "--deleted"], in: root, variables) ?? [])
        var files = visible.filter { !deleted.contains($0) }.map { ListedFile(path: $0, isIgnored: false) }
        if includingIgnored {
            let ignored = await listed(["ls-files", "-z", "--others", "--ignored", "--exclude-standard"], in: root, variables) ?? []
            files += ignored.map { ListedFile(path: $0, isIgnored: true) }
        }
        files = files.filter { !$0.path.hasSuffix("/") && !Self.isHidden($0.path) }
        return FileListing(files: Array(files.prefix(limit)), isComplete: files.count <= limit)
    }

    private func listed(_ arguments: [String], in root: String, _ variables: [String: String]) async -> [String]? {
        do {
            let result = try await ToolProcess.run(["-C", root] + arguments, tool: "git", environment: variables, timeout: Self.listingTimeout)
            guard result.status == 0 else { return nil }
            return result.output.split(separator: "\0").map(String.init)
        } catch {
            Log.git.error("git ls-files did not start: \(String(describing: error), privacy: .private)")
            return nil
        }
    }

    private static func walk(_ root: String, limit: Int) -> FileListing {
        guard let walker = FileManager.default
            .enumerator(at: URL(filePath: root, directoryHint: .isDirectory), includingPropertiesForKeys: [.isRegularFileKey])
        else {
            return FileListing(files: [], isComplete: true)
        }
        var files: [ListedFile] = []
        for case let url as URL in walker {
            if hidden.contains(url.lastPathComponent) {
                walker.skipDescendants()
                continue
            }
            guard (try? url.resourceValues(forKeys: [.isRegularFileKey]))?.isRegularFile == true else { continue }
            guard files.count < limit else { return FileListing(files: files, isComplete: false) }
            files.append(ListedFile(path: String(url.path(percentEncoded: false).dropFirst(root.count + 1)), isIgnored: false))
        }
        return FileListing(files: files, isComplete: true)
    }

    private static func isHidden(_ path: String) -> Bool {
        path.split(separator: "/").contains { hidden.contains(String($0)) }
    }

    private func gitVariables() async -> [String: String] {
        var variables = await environment()
        for name in GitWorktrees.redirects {
            variables[name] = nil
        }
        variables["GIT_TERMINAL_PROMPT"] = "0"
        return variables
    }

    /// A folder is asked with a trailing slash, so patterns such as `build/` match it. Exit 1 means nothing is ignored, and 128 means no repository.
    private func ignored(_ entries: [FolderEntry], in folder: String) async -> Set<String> {
        guard !entries.isEmpty else { return [] }
        let variables = await gitVariables()
        let input = Data(entries.map { $0.isFolder ? "\($0.path)/" : $0.path }.joined(separator: "\0").utf8)
        let result: ToolResult
        do {
            result = try await ToolProcess.run(
                ["-C", folder, "check-ignore", "-z", "--stdin"],
                tool: "git",
                environment: variables,
                timeout: Self.timeout,
                input: input,
            )
        } catch {
            Log.git.error("git check-ignore did not start: \(String(describing: error), privacy: .private)")
            return []
        }
        guard result.status == 0 else { return [] }
        return Set(result.output.split(separator: "\0").map { $0.hasSuffix("/") ? String($0.dropLast()) : String($0) })
    }
}
