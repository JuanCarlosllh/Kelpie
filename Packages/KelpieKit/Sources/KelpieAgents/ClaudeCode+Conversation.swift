import KelpieCore

public extension ClaudeCode {
    /// Stands in for `claude` in every command Kelpie starts, so `make smoke` needs no Claude login.
    static let programKey = "KELPIE_CLAUDE"

    /// Claude Code asks before it reads outside its working folders, so the images folder joins them.
    static func conversationCommand(program: String, images: String, skipsPermissions: Bool = false) -> String {
        let skipping = skipsPermissions ? ["--dangerously-skip-permissions", "--settings", unsandboxed] : []
        return ([program] + skipping + ["--add-dir", images]).map(ShellWords.quoted).joined(separator: " ")
    }
}
