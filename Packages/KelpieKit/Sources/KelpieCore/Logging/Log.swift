import os

public enum Log {
    public static let subsystem = "dev.kelpie"
    public static let control = Logger(subsystem: subsystem, category: "control")
}
