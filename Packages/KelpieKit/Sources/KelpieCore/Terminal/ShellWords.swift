public enum ShellWords {
    /// One word for `sh -c` whatever it holds: single quotes, with each `'` written as `'\''`.
    public static func quoted(_ word: String) -> String {
        "'" + word.replacingOccurrences(of: "'", with: #"'\''"#) + "'"
    }
}
