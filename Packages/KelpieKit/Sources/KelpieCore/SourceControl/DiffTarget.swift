import Foundation

public enum DiffScope: Equatable, Hashable, Sendable {
    /// The working folder against HEAD, staged and unstaged together.
    case uncommitted
    /// The working folder against where the branch left main.
    case branch
    /// One commit against its first parent.
    case commit(String)
}

/// A review: every file of one scope in one repository. Which file shows is never part of it.
public struct DiffTarget: Equatable, Hashable, Sendable {
    public let root: String
    public let scope: DiffScope

    public init(root: String, scope: DiffScope) {
        self.root = root
        self.scope = scope
    }
}

public extension DiffTarget {
    /// `diff:/abs/root?scope=commit&commit=hash`, always in this order, so an open tab is found by comparing strings.
    var location: String {
        var components = URLComponents()
        components.scheme = "diff"
        components.path = root
        var items = [URLQueryItem(name: "scope", value: scope.name)]
        if case let .commit(hash) = scope { items.append(URLQueryItem(name: "commit", value: hash)) }
        components.queryItems = items
        return components.string ?? ""
    }

    /// A `file` item, written before reviews, is only where to scroll.
    static func parse(_ location: String) -> (target: DiffTarget, file: String?)? {
        guard let components = URLComponents(string: location), components.scheme == "diff", components.path.hasPrefix("/") else { return nil }
        let items = Dictionary((components.queryItems ?? []).map { ($0.name, $0.value ?? "") }) { first, _ in first }
        guard let scope = DiffScope(name: items["scope"], commit: items["commit"]) else { return nil }
        return (DiffTarget(root: components.path, scope: scope), items["file"].flatMap { $0.isEmpty ? nil : $0 })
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
