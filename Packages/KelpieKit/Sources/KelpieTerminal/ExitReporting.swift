enum ExitReporting {
    /// Ghostty starts commands through `login`, which always exits 0, so the status is sent as OSC 133 instead.
    static func wrap(_ command: String) -> String {
        let script = """
        printf '\\033]133;C\\007'
        \(command)
        kelpie_status=$?
        printf '\\033]133;D;%d\\007' "$kelpie_status"
        exit "$kelpie_status"
        """
        return "/bin/bash --noprofile --norc -c " + quoted(script)
    }

    private static func quoted(_ text: String) -> String {
        "'" + text.replacingOccurrences(of: "'", with: #"'\''"#) + "'"
    }
}
