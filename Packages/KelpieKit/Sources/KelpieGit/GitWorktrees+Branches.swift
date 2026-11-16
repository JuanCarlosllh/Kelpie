import Foundation
import KelpieCore

extension GitWorktrees {
    public func fetch(_ branch: String, in folder: String) async -> Bool {
        let refspec = "+refs/heads/\(branch):refs/remotes/origin/\(branch)"
        let fetched = try? await git(["-C", folder, "fetch", "--quiet", "--no-tags", "origin", refspec], timeout: Self.fetchTimeout)
        return fetched?.status == 0
    }

    public func defaultBase(in folder: String) async throws(WorktreeError) -> String {
        if let name = try await originDefault(in: folder) { return "origin/\(name)" }
        return try await mainBranch(in: folder).name
    }

    public func branches(in folder: String) async throws(WorktreeError) -> [ListedBranch] {
        let format = "--format=%(refname)%00%(symref)%00%(committerdate:unix)%00%(upstream:short)%00%(worktreepath)"
        let output = try await read(["-C", folder, "for-each-ref", format, "refs/heads", "refs/remotes/origin"])
        return output.split(separator: "\n").compactMap { line in
            let fields = line.split(separator: "\0", omittingEmptySubsequences: false).map(String.init)
            guard fields.count == 5, fields[1].isEmpty else { return nil }
            let isLocal = fields[0].hasPrefix("refs/heads/")
            return ListedBranch(
                name: isLocal ? String(fields[0].dropFirst("refs/heads/".count)) : String(fields[0].dropFirst("refs/remotes/".count)),
                location: isLocal ? .local : .origin,
                committed: Date(timeIntervalSince1970: TimeInterval(fields[2]) ?? 0),
                upstream: fields[3].isEmpty ? nil : fields[3],
                checkout: fields[4].isEmpty ? nil : Folder.realPath(fields[4]) ?? fields[4],
            )
        }
    }

    static func ref(of base: String) -> String {
        base.hasPrefix("origin/") ? "refs/remotes/\(base)" : "refs/heads/\(base)"
    }

    /// The branch name a base on origin fetches. A name git refuses is never put in a refspec.
    func baseOnOrigin(_ base: String, in folder: String) async throws(WorktreeError) -> String? {
        guard base.hasPrefix("origin/") else { return nil }
        let name = String(base.dropFirst("origin/".count))
        let format = try await git(["-C", folder, "check-ref-format", "refs/heads/\(name)"], timeout: Self.readTimeout)
        guard format.status == 0, !name.hasPrefix("-") else { throw .unknownBase(base) }
        return name
    }

    func commit(of ref: String, in folder: String) async throws(WorktreeError) -> String? {
        let result = try await git(["-C", folder, "rev-parse", "--verify", "--quiet", "\(ref)^{commit}"], timeout: Self.readTimeout)
        guard result.status != Self.notRepository else { throw .notRepository }
        return result.status == 0 ? result.output.trimmingCharacters(in: .whitespacesAndNewlines) : nil
    }

    /// Origin's HEAD names its default branch. A remote added by hand may lack it, so main and then master stand in.
    private func originDefault(in folder: String) async throws(WorktreeError) -> String? {
        guard try await git(["-C", folder, "config", "--get", "remote.origin.url"], timeout: Self.readTimeout).status == 0 else { return nil }
        let head = try await git(["-C", folder, "symbolic-ref", "--quiet", "refs/remotes/origin/HEAD"], timeout: Self.readTimeout)
        let named = head.status == 0 ? head.output.trimmingCharacters(in: .whitespacesAndNewlines).dropFirst("refs/remotes/origin/".count) : ""
        for name in [String(named), "main", "master"] where !name.isEmpty {
            if try await commit(of: "refs/remotes/origin/\(name)", in: folder) != nil { return name }
        }
        return nil
    }
}
