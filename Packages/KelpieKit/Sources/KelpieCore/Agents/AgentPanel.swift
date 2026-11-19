/// Claude Code's agent panel under the prompt. Once the user shows a subagent there, whatever is typed goes to that subagent.
/// Escape would stop the shown subagent, so the way back is the panel itself: select the main row and press Return.
public enum AgentPanel {
    public enum Key: Equatable, Sendable {
        case up, down, enter
    }

    /// Nil once the main agent shows, or with no panel. Claude Code 2.1.328 fills the circle of the shown agent and marks the selected row with ❯.
    public static func keyToShowMain(on screen: String) -> Key? {
        let lines = screen.split(separator: "\n", omittingEmptySubsequences: false).suffix(24).map(String.init)
        guard let main = lines.lastIndex(where: { row(in: $0)?.name == "main" }), let mainRow = row(in: lines[main]) else { return nil }
        if mainRow.isShown { return nil }
        if mainRow.isSelected { return .enter }
        let below = lines[(main + 1)...].prefix { row(in: $0) != nil }
        return below.contains { row(in: $0)?.isSelected == true } ? .up : .down
    }

    private struct Row {
        let name: String
        let isShown: Bool
        let isSelected: Bool
    }

    /// A row starts with two spaces, or ❯ and a space when selected, so the ⏺ that opens a reply never counts.
    private static func row(in line: String) -> Row? {
        guard let match = line.wholeMatch(of: /(  |❯ )([⏺◯]) (\S+)(.*)/) else { return nil }
        return Row(name: String(match.3), isShown: match.2 == "⏺", isSelected: match.1 == "❯ ")
    }
}
