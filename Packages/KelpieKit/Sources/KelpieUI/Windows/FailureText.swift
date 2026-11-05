import KelpieCore

struct FailureText: Equatable {
    let message: String
    let details: String

    /// The window only names tabs it shows, so an unknown one closed before its command ran.
    static func of(_ error: any Error, from descriptor: CommandDescriptor) -> FailureText? {
        let reason: String
        switch error {
        case TerminalError.unknown: return nil
        case let CommandError.invalidArguments(text): reason = text
        case let error as CustomStringConvertible: reason = error.description
        default: reason = String(describing: error)
        }
        let message = "\(descriptor.title.trimmingCharacters(in: ["…"])) failed"
        return FailureText(message: message, details: reason.prefix(1).uppercased() + reason.dropFirst() + ".")
    }
}
