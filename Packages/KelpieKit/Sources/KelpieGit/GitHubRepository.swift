import Foundation

struct GitHubRepository: Equatable {
    private static let host = "github.com"
    private static let schemes: Set = ["https", "http", "ssh", "git"]

    let owner: String
    let name: String

    init(owner: String, name: String) {
        self.owner = owner
        self.name = name
    }

    /// Reads the scp, ssh and https forms of a remote. Other hosts, GitHub Enterprise included, have none.
    init?(remote: String) {
        let text = remote.trimmingCharacters(in: .whitespacesAndNewlines)
        let path: Substring
        if let url = URL(string: text), let scheme = url.scheme, Self.schemes.contains(scheme) {
            guard url.host?.lowercased() == Self.host else { return nil }
            path = Substring(url.path)
        } else if let colon = text.firstIndex(of: ":"), text[..<colon].split(separator: "@").last?.lowercased() == Self.host {
            path = text[text.index(after: colon)...]
        } else {
            return nil
        }
        let parts = path.split(separator: "/")
        guard parts.count == 2 else { return nil }
        let name = parts[1].hasSuffix(".git") ? parts[1].dropLast(4) : parts[1]
        guard !name.isEmpty else { return nil }
        self.init(owner: String(parts[0]), name: String(name))
    }
}
