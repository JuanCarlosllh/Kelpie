/// What the start form's Model field suggests for `claude --model`.
public enum ClaudeModels {
    /// Claude Code's own aliases, which always name its current models.
    public static let aliases = ["opus", "sonnet", "haiku", "opusplan", "sonnet[1m]"]
    public static let recentCount = 5

    /// The aliases, then the full model IDs the user ran lately, the most tokens first.
    public static func suggestions(recent uses: [TokenUse]) -> [String] {
        let tokens = uses.filter { $0.model.hasPrefix("claude-") }.reduce(into: [String: Int]()) { $0[$1.model, default: 0] += $1.tokens }
        let recent = tokens.sorted { ($1.value, $0.key) < ($0.value, $1.key) }.prefix(recentCount).map(\.key)
        return aliases + recent
    }
}
