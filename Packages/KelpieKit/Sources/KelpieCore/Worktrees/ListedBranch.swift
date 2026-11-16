import Foundation

/// A local branch or a branch of origin, as the branch suggestions show it.
public struct ListedBranch: Equatable, Sendable {
    public enum Location: Equatable, Sendable {
        case local
        case origin
        /// A local branch with a branch of origin of the same name, listed once under the local name.
        case both
    }

    /// `NAME` for a local branch, `origin/NAME` for a branch of origin.
    public let name: String
    public let location: Location
    public let committed: Date
    /// The upstream as `origin/NAME`.
    public let upstream: String?
    /// The worktree that has the branch checked out.
    public let worktreePath: String?

    public init(name: String, location: Location, committed: Date, upstream: String? = nil, worktreePath: String? = nil) {
        self.name = name
        self.location = location
        self.committed = committed
        self.upstream = upstream
        self.worktreePath = worktreePath
    }

    /// The folder of the worktree that has the branch checked out.
    public var worktreeFolderName: String? {
        worktreePath.map { ($0 as NSString).lastPathComponent }
    }

    /// A branch of origin also starts with the text when its name without `origin/` does.
    func starts(with prefix: String) -> Bool {
        let name = name.lowercased()
        return name.hasPrefix(prefix) || (location == .origin && name.dropFirst("origin/".count).hasPrefix(prefix))
    }
}

public extension [ListedBranch] {
    /// The branches holding the text in any case, those starting with it first, each newest first.
    func ranked(matching text: String) -> [ListedBranch] {
        let query = text.lowercased()
        let newest = sorted { ($0.committed, $1.name) > ($1.committed, $0.name) }
        guard !query.isEmpty else { return newest }
        let matching = newest.filter { $0.name.lowercased().contains(query) }
        return matching.filter { $0.starts(with: query) } + matching.filter { !$0.starts(with: query) }
    }

    /// A local branch and its namesake on origin as one `both` branch, dated by the newer of the two.
    func mergedWithOrigin() -> [ListedBranch] {
        let local = Set(filter { $0.location == .local }.map(\.name))
        let origin = Dictionary(filter { $0.location == .origin }.map { ($0.name, $0.committed) }) { first, _ in first }
        return compactMap { branch in
            if branch.location == .origin { return local.contains(String(branch.name.dropFirst("origin/".count))) ? nil : branch }
            guard let committed = origin["origin/\(branch.name)"] else { return branch }
            return ListedBranch(
                name: branch.name, location: .both, committed: Swift.max(branch.committed, committed), upstream: branch.upstream,
                worktreePath: branch.worktreePath,
            )
        }
    }
}
