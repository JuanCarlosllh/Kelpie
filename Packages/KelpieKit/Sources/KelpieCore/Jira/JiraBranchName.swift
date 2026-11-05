import Foundation

public enum JiraBranchName {
    public static let slugLimit = 50

    private static let transliterations: [(String, String)] = [
        ("ß", "ss"), ("æ", "ae"), ("Æ", "ae"), ("œ", "oe"), ("Œ", "oe"),
        ("ø", "o"), ("Ø", "o"), ("ł", "l"), ("Ł", "l"), ("đ", "d"), ("Đ", "d"),
    ]

    public static func make(key: JiraIssueKey, summary: String) -> String {
        let slug = slug(of: summary)
        return slug.isEmpty ? key.rawValue : "\(key.rawValue)/\(slug)"
    }

    private static func slug(of summary: String) -> String {
        var text = summary
        for (pattern, replacement) in transliterations {
            text = text.replacing(pattern, with: replacement)
        }
        text = text.folding(options: [.diacriticInsensitive, .widthInsensitive, .caseInsensitive], locale: nil).lowercased()
        let dashed = text
            .replacing(/['’‘ʼ]/, with: "")
            .replacing(/[^a-z0-9]+/, with: "-")
            .trimmingCharacters(in: ["-"])
        return cut(dashed).trimmingCharacters(in: ["-"])
    }

    private static func cut(_ slug: String) -> String {
        guard slug.count > slugLimit else { return slug }
        let head = slug.prefix(slugLimit)
        let next = slug[slug.index(slug.startIndex, offsetBy: slugLimit)]
        if next == "-" { return String(head) }
        guard let dash = head.lastIndex(of: "-") else { return String(head) }
        return String(head[..<dash])
    }
}
