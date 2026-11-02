import Foundation
import KelpieCore

struct GitStatus: Equatable {
    /// Nil before the first commit.
    var head: String?
    /// Nil on a detached HEAD.
    var branch: String?
    var untracked: [String] = []
    var conflicted: [String] = []
}

/// Reads the NUL-separated output of `diff --raw --numstat -z`, `log -z` and `status --porcelain=v2 -z`.
enum GitChangeOutput {
    private struct Entry {
        let letters: Substring
        let path: String
        let previous: String?
    }

    static func diff(_ data: Data) -> [FileChange] {
        changes(fields(data)[...])
    }

    /// Records start with 0x1E, the header fields part on 0x1F, and a merge has no body.
    static func log(_ data: Data) -> [BranchCommit] {
        data.split(separator: 0x1E).compactMap { record in
            guard let end = record.firstIndex(of: 0) else { return nil }
            let header = (String(bytes: record[..<end], encoding: .utf8) ?? "").split(separator: "\u{1F}", maxSplits: 4, omittingEmptySubsequences: false)
            guard header.count == 5, let seconds = TimeInterval(header[2]) else { return nil }
            var body = record[(end + 1)...]
            if body.first == UInt8(ascii: "\n") { body = body.dropFirst() }
            return BranchCommit(
                hash: String(header[0]),
                author: String(header[1]),
                date: Date(timeIntervalSince1970: seconds),
                parents: header[3].split(separator: " ").map(String.init),
                subject: String(header[4]),
                files: changes(fields(Data(body))[...]),
            )
        }
    }

    static func status(_ data: Data) -> GitStatus {
        var status = GitStatus()
        var entries = fields(data)[...]
        while let entry = entries.popFirst() {
            switch entry.first {
            case "#":
                read(header: entry, into: &status)
            case "?":
                status.untracked.append(String(entry.dropFirst(2)))
            case "u":
                status.conflicted.append(path(of: entry, after: 10))
            case "2":
                _ = entries.popFirst()
            default:
                break
            }
        }
        return status
    }

    private static func read(header: String, into status: inout GitStatus) {
        if let oid = header.after("# branch.oid "), oid != "(initial)" { status.head = oid }
        if let head = header.after("# branch.head "), head != "(detached)" { status.branch = head }
    }

    /// The status entries come first, then the counts in the same order, so they pair by position.
    private static func changes(_ fields: ArraySlice<String>) -> [FileChange] {
        var fields = fields
        var entries: [Entry] = []
        while let field = fields.first, field.hasPrefix(":") {
            fields.removeFirst()
            let letters = field.split(separator: " ").last ?? ""
            let isRename = letters.hasPrefix("R") || letters.hasPrefix("C")
            let first = fields.popFirst() ?? ""
            let second = isRename ? fields.popFirst() : nil
            entries.append(Entry(letters: letters, path: second ?? first, previous: second == nil ? nil : first))
        }
        var counts: [(Int?, Int?)] = []
        while let field = fields.popFirst() {
            let parts = field.split(separator: "\t", maxSplits: 2, omittingEmptySubsequences: false)
            guard parts.count == 3 else { continue }
            if parts[2].isEmpty { fields = fields.dropFirst(2) }
            counts.append((Int(parts[0]), Int(parts[1])))
        }
        return entries.enumerated().map { index, entry in
            let count = counts.indices.contains(index) ? counts[index] : (nil, nil)
            return FileChange(path: entry.path, previousPath: entry.previous, status: status(entry.letters), additions: count.0, deletions: count.1)
        }
    }

    private static func status(_ letters: Substring) -> ChangeStatus {
        switch letters.first {
        case "A", "C": .added
        case "D": .deleted
        case "R": .renamed
        case "U": .conflicted
        default: .modified
        }
    }

    private static func path(of entry: String, after count: Int) -> String {
        String(entry.split(separator: " ", maxSplits: count, omittingEmptySubsequences: false).last ?? "")
    }

    private static func fields(_ data: Data) -> [String] {
        data.split(separator: 0, omittingEmptySubsequences: true).map { String(bytes: $0, encoding: .utf8) ?? "" }
    }
}

private extension String {
    func after(_ prefix: String) -> String? {
        hasPrefix(prefix) ? String(dropFirst(prefix.count)) : nil
    }
}
