import Foundation
import KelpieCore

/// The TextMate scopes that stand for each highlight kind, tried in order.
enum ScopeMap {
    static let scopes: KeyValuePairs<String, [String]> = [
        "keyword": ["keyword.control", "storage.type", "storage.modifier"],
        "string": ["string.quoted"],
        "comment": ["comment.line"],
        "type": ["entity.name.type", "entity.name.class", "support.type", "support.class"],
        "function": ["entity.name.function", "support.function", "meta.function-call"],
        "number": ["constant.numeric"],
        "constant": ["constant.language", "support.constant", "variable.other.constant"],
        "property": ["variable.other.property", "variable.other.object.property", "support.type.property-name", "meta.object-literal.key"],
        "variable": ["variable.other", "variable.parameter"],
        "operator": ["keyword.operator"],
        "punctuation": ["punctuation.separator"],
        "tag": ["entity.name.tag"],
        "attribute": ["entity.other.attribute-name"],
        "heading": ["markup.heading", "entity.name.section"],
        "link": ["markup.underline.link", "string.other.link"],
    ]

    /// User constants are `variable.other.constant`, which only a rule naming it exactly may colour, never a broad `variable` rule.
    static let exact = ["constant": "variable.other.constant"]

    private static let compound = CharacterSet.whitespaces.union(CharacterSet(charactersIn: "()|&"))

    /// A kind that no rule colours stays out, so the editor's fallback for it applies.
    static func syntax(for rules: [TokenRule], over background: RGB) -> [String: RGB] {
        var syntax: [String: RGB] = [:]
        for (kind, candidates) in scopes {
            let own = exact[kind].flatMap { colour(of: $0, in: rules, exactly: true) }
            if let colour = own ?? candidates.lazy.compactMap({ colour(of: $0, in: rules) }).first {
                syntax[kind] = colour.over(background)
            }
        }
        return syntax
    }

    /// The deepest matching selector wins, and the later rule wins a tie, as in VS Code.
    static func colour(of scope: String, in rules: [TokenRule], exactly: Bool = false) -> RGBA? {
        let full = scope.split(separator: ".").count
        var best: (depth: Int, colour: RGBA)?
        for rule in rules {
            guard let foreground = rule.foreground,
                  let depth = rule.selectors.compactMap({ Self.depth(of: $0, matching: scope) }).max(),
                  !exactly || depth == full, depth >= best?.depth ?? 0
            else { continue }
            best = (depth, foreground)
        }
        return best?.colour
    }

    /// Descendant, exclusion and grouped selectors depend on context the highlighter does not have, so they never match.
    private static func depth(of selector: String, matching scope: String) -> Int? {
        guard selector.rangeOfCharacter(from: compound) == nil else { return nil }
        let wanted = selector.split(separator: ".")
        let given = scope.split(separator: ".")
        guard !wanted.isEmpty, wanted.count <= given.count, zip(wanted, given).allSatisfy(==) else { return nil }
        return wanted.count
    }
}
