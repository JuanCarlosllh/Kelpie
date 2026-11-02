/// A terminal is identified by its tab.
public typealias TerminalID = TabID

public extension TerminalID {
    static func target(in arguments: [String: String]) throws(CommandError) -> TerminalID? {
        try arguments.rejectUnknown(allowing: "terminal")
        guard let value = arguments["terminal"] else { return nil }
        guard let number = Int(value), number > 0 else {
            throw .invalidArguments("terminal must be a terminal ID from kelpie state")
        }
        return TerminalID(rawValue: number)
    }
}
