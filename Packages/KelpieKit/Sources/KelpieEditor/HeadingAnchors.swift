/// The anchors GitHub gives headings, so a link written for GitHub lands on the same heading in the reader.
public enum HeadingAnchors {
    /// In document order: a repeat gets the first free `-1`, `-2` suffix, as GitHub's slugger does.
    public static func slugs(_ titles: [String]) -> [String] {
        var counts: [String: Int] = [:]
        return titles.map { title in
            let original = slug(title)
            var anchor = original
            while counts[anchor] != nil {
                let next = (counts[original] ?? 0) + 1
                counts[original] = next
                anchor = "\(original)-\(next)"
            }
            counts[anchor] = 0
            return anchor
        }
    }

    private static func slug(_ title: String) -> String {
        String(title.lowercased().compactMap { character -> Character? in
            if character.isLetter || character.isNumber || character == "_" || character == "-" { return character }
            return character == " " ? "-" : nil
        })
    }
}
