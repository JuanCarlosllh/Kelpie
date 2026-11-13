import os

public enum LoggedError {
    /// The type and case of an error without the values it carries, which may be command arguments.
    public static func kind(of error: any Error) -> String {
        let type = String(describing: Swift.type(of: error))
        let mirror = Mirror(reflecting: error)
        guard mirror.displayStyle == .enum, let label = mirror.children.first?.label else { return type }
        return "\(type).\(label)"
    }
}

public extension Logger {
    func commandFailed(_ command: CommandDescriptor, from place: String, _ error: any Error) {
        let kind = LoggedError.kind(of: error)
        self.error("""
        \(command.id.rawValue, privacy: .public) failed from \(place, privacy: .public): \
        \(kind, privacy: .public) \(String(describing: error), privacy: .private)
        """)
    }
}
