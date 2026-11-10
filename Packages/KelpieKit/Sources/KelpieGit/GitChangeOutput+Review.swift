import Foundation
import KelpieCore

struct ListedChange: Equatable {
    let change: FileChange
    let oldBlob: String?
    let newBlob: String?
}

extension GitChangeOutput {
    private static let chunkHeader = Data("diff --git ".utf8)

    /// `diff --raw -z -p --no-abbrev`: git prints every record, a NUL, then the chunks of each record in the same order.
    /// A type change, such as a file that became a link, has two: its deletion and its creation.
    /// Nil when they do not pair, which no read should turn into a wrong file.
    static func review(_ data: Data) -> [(record: ListedChange, chunk: Data)]? {
        var rest = data[...]
        var fields: [String] = []
        var spans: [Int] = []
        while rest.first == UInt8(ascii: ":") {
            guard let record = field(&rest) else { return nil }
            fields.append(record)
            spans.append(record.split(separator: " ").last == "T" ? 2 : 1)
            for _ in 0 ..< (hasTwoPaths(record) ? 2 : 1) {
                guard let path = field(&rest) else { return nil }
                fields.append(path)
            }
        }
        let records = listed(fields[...])
        let chunks = chunks(of: rest.drop { $0 == 0 })
        guard spans.reduce(0, +) == chunks.count else { return nil }
        var start = 0
        return zip(records, spans).map { record, span in
            defer { start += span }
            return (record, chunks[start ..< start + span].reduce(Data(), +))
        }
    }

    /// `cat-file --batch-check`: the size of each blob it found.
    static func sizes(_ data: Data) -> [String: Int] {
        var sizes: [String: Int] = [:]
        for line in (String(bytes: data, encoding: .utf8) ?? "").split(separator: "\n") {
            let parts = line.split(separator: " ")
            if parts.count == 3, parts[1] == "blob", let size = Int(parts[2]) { sizes[String(parts[0])] = size }
        }
        return sizes
    }

    /// `cat-file --batch`: a header line, the bytes, then a newline. A blob may hold newlines and NULs, so only its size says where it ends.
    static func blobs(_ data: Data) -> [String: Data] {
        var blobs: [String: Data] = [:]
        var rest = data[...]
        while let end = rest.firstIndex(of: 0x0A) {
            let parts = (String(bytes: rest[..<end], encoding: .utf8) ?? "").split(separator: " ")
            rest = rest[(end + 1)...]
            guard parts.count == 3, let size = Int(parts[2]) else { continue }
            guard rest.count >= size else { break }
            blobs[String(parts[0])] = Data(rest.prefix(size))
            rest = rest.dropFirst(size + 1)
        }
        return blobs
    }

    private static func field(_ rest: inout Data.SubSequence) -> String? {
        guard let end = rest.firstIndex(of: 0) else { return nil }
        let field = String(bytes: rest[..<end], encoding: .utf8) ?? ""
        rest = rest[(end + 1)...]
        return field
    }

    /// Only a header starts a line with `diff --git `. A content line starts with a space, `+` or `-`.
    private static func chunks(of patch: Data.SubSequence) -> [Data] {
        var starts: [Data.Index] = []
        var search = patch.startIndex
        while let found = patch.range(of: chunkHeader, in: search ..< patch.endIndex) {
            if found.lowerBound == patch.startIndex || patch[found.lowerBound - 1] == 0x0A { starts.append(found.lowerBound) }
            search = found.upperBound
        }
        return starts.indices.map { index in
            Data(patch[starts[index] ..< (index + 1 < starts.count ? starts[index + 1] : patch.endIndex)])
        }
    }
}
