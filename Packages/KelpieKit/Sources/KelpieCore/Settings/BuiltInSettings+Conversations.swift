public extension SettingDescriptor {
    static let skipConversationPermissions = SettingDescriptor(
        key: "terminal.skip-conversation-permissions", title: "Skip permissions in new Claude Code conversations",
        keywords: ["yolo", "dangerously", "bypass", "prompts", "approval", "sandbox", "claude"], section: .terminal, group: "Claude Code",
        kind: .toggle,
        note: "Starts New Claude Code Conversation with --dangerously-skip-permissions and no sandbox. A claude you type keeps its own flags.",
        fallback: .bool(false),
    )
}

public enum ConversationPermissions {
    public static func skipped(_ values: SettingValues) -> Bool {
        values.resolved(.skipConversationPermissions) == .bool(true)
    }
}
