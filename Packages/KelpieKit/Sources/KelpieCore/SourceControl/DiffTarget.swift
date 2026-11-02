import Foundation

public enum DiffScope: Equatable, Hashable, Sendable {
    /// The working folder against HEAD, staged and unstaged together.
    case uncommitted
    /// The working folder against where the branch left main.
    case branch
    /// One commit against its first parent.
    case commit(String)
}

public struct DiffTarget: Equatable, Hashable, Sendable {
    public let root: String
    /// Relative to `root`.
    public let path: String
    public let scope: DiffScope

    public init(root: String, path: String, scope: DiffScope) {
        self.root = root
        self.path = path
        self.scope = scope
    }
}

public extension DiffTarget {
    /// `diff:/abs/root?file=rel/path&scope=commit&commit=hash`, always in this order, so an open tab is found by comparing strings.
    var location: String {
        var components = URLComponents()
        components.scheme = "diff"
        components.path = root
        var items = [URLQueryItem(name: "file", value: path), URLQueryItem(name: "scope", value: scope.name)]
        if case let .commit(hash) = scope { items.append(URLQueryItem(name: "commit", value: hash)) }
        components.queryItems = items
        return components.string ?? ""
    }

    init?(location: String) {
        guard let components = URLComponents(string: location), components.scheme == "diff", components.path.hasPrefix("/") else { return nil }
        let items = Dictionary((components.queryItems ?? []).map { ($0.name, $0.value ?? "") }) { first, _ in first }
        guard let path = items["file"], !path.isEmpty, let scope = DiffScope(name: items["scope"], commit: items["commit"]) else { return nil }
        self.init(root: components.path, path: path, scope: scope)
    }
}

public extension DiffScope {
    var name: String {
        switch self {
        case .uncommitted: "uncommitted"
        case .branch: "branch"
        case .commit: "commit"
        }
    }

    init?(name: String?, commit: String?) {
        switch name {
        case "uncommitted": self = .uncommitted
        case "branch": self = .branch
        case "commit":
            guard let commit, !commit.isEmpty else { return nil }
            self = .commit(commit)
        default: return nil
        }
    }
}
