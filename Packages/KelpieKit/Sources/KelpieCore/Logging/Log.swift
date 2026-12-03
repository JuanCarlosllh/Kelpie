import os

public enum Log {
    public static let subsystem = "dev.kelpie"
    public static let control = Logger(subsystem: subsystem, category: "control")
    public static let commands = Logger(subsystem: subsystem, category: "commands")
    public static let terminal = Logger(subsystem: subsystem, category: "terminal")
    public static let projects = Logger(subsystem: subsystem, category: "projects")
    public static let git = Logger(subsystem: subsystem, category: "git")
    public static let sessions = Logger(subsystem: subsystem, category: "sessions")
    public static let layout = Logger(subsystem: subsystem, category: "layout")
    public static let settings = Logger(subsystem: subsystem, category: "settings")
    public static let editor = Logger(subsystem: subsystem, category: "editor")
    public static let jira = Logger(subsystem: subsystem, category: "jira")
    public static let themes = Logger(subsystem: subsystem, category: "themes")
    public static let extensions = Logger(subsystem: subsystem, category: "extensions")
    public static let usage = Logger(subsystem: subsystem, category: "usage")
    public static let orchestrator = Logger(subsystem: subsystem, category: "orchestrator")
    public static let notifications = Logger(subsystem: subsystem, category: "notifications")
    public static let update = Logger(subsystem: subsystem, category: "update")
    /// Intervals show in Instruments under Points of Interest.
    public static let signposts = OSSignposter(subsystem: subsystem, category: .pointsOfInterest)
}
