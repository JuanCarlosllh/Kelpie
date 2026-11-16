import Foundation

/// Which files a new worktree checks out.
public enum WorktreeCheckout: Equatable, Sendable {
    case full
    /// A cone-mode sparse checkout of these folders of the base, plus the files at the root.
    case sparse([String])

    /// `sparse=FOLDERS` has one folder per line, because a folder name may hold spaces.
    public init(sparse text: String) throws(CommandError) {
        var folders: [String] = []
        for line in text.split(whereSeparator: \.isNewline) {
            let folder = Self.folder(String(line))
            guard !folder.isEmpty else { continue }
            guard !folder.split(separator: "/").contains(where: { $0 == "." || $0 == ".." }) else {
                throw .invalidArguments("the sparse folder \(folder) is not a folder of the repository")
            }
            if !folders.contains(folder) { folders.append(folder) }
        }
        guard !folders.isEmpty else { throw .invalidArguments("the sparse folder list is empty") }
        self = .sparse(folders)
    }

    static func folder(_ typed: String) -> String {
        typed.trimmingCharacters(in: .whitespaces).trimmingCharacters(in: CharacterSet(charactersIn: "/"))
    }
}

public extension WorktreeManaging {
    @discardableResult
    func add(at path: String, start: WorktreeStart, in folder: String) async throws(WorktreeError) -> WorktreeAddition {
        try await add(at: path, start: start, checkout: .full, in: folder)
    }
}
