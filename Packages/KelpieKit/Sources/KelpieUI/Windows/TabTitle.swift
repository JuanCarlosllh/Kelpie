enum TabTitle {
    /// Shells title a tab with an abbreviated folder path, whose last folder is the part that tells tabs apart.
    static func short(_ title: String) -> String {
        guard title.hasPrefix("/") || title.hasPrefix("~"), let last = title.split(separator: "/").last else { return title }
        return String(last)
    }
}
