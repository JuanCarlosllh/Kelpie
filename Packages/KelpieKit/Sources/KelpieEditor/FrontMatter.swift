/// The YAML that opens a plan or a skill, which CommonMark would draw as a rule and a heading.
public enum FrontMatter {
    /// Without a closing line or a `key:` line between the rules, the text is not front matter and stays whole.
    public static func split(_ text: String) -> (yaml: String?, body: String) {
        let content = text.hasPrefix("\u{FEFF}") ? text.dropFirst() : text[...]
        let lines = content.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline)
        guard lines.first.map(trimmed) == "---",
              let close = lines.dropFirst().firstIndex(where: { ["---", "..."].contains(trimmed($0)) })
        else { return (nil, text) }
        let yaml = lines[1 ..< close]
        guard yaml.contains(where: { $0.prefixMatch(of: /[\w-]+\s*:/) != nil }) else { return (nil, text) }
        let body = lines.indices.contains(close + 1) ? content[lines[close + 1].startIndex...] : ""
        return (yaml.joined(separator: "\n"), String(body))
    }

    private static func trimmed(_ line: Substring) -> Substring {
        line[..<(line.lastIndex { !$0.isWhitespace }.map(line.index(after:)) ?? line.startIndex)]
    }
}
