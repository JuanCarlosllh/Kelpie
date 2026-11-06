import Foundation

/// One `tokenColors` rule. A rule without a scope holds the theme's own foreground and background.
struct TokenRule: Equatable, Sendable {
    let selectors: [String]
    let isGlobal: Bool
    let foreground: RGBA?
    let background: RGBA?

    init?(_ object: Any) {
        guard let rule = object as? [String: Any], let settings = rule["settings"] as? [String: Any] else { return nil }
        let scope = rule["scope"]
        selectors = Self.selectors(scope)
        isGlobal = scope == nil || (scope as? String)?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == true
        foreground = (settings["foreground"] as? String).flatMap(RGBA.init(hex:))
        background = (settings["background"] as? String).flatMap(RGBA.init(hex:))
        guard foreground != nil || background != nil, isGlobal || !selectors.isEmpty else { return nil }
    }

    private static func selectors(_ scope: Any?) -> [String] {
        let parts = (scope as? String).map { [$0] } ?? (scope as? [Any])?.compactMap { $0 as? String } ?? []
        return parts.flatMap { $0.split(separator: ",") }
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
    }
}
