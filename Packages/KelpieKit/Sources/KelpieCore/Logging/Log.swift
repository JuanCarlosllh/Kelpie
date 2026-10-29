import os

public enum Log {
    public static let subsystem = "dev.kelpie"
    public static let control = Logger(subsystem: subsystem, category: "control")
    public static let commands = Logger(subsystem: subsystem, category: "commands")
    public static let terminal = Logger(subsystem: subsystem, category: "terminal")
    public static let projects = Logger(subsystem: subsystem, category: "projects")
    public static let git = Logger(subsystem: subsystem, category: "git")
}
