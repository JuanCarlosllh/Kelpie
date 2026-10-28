public enum CommandError: Error, Equatable {
    case unknown(CommandID)
    case invalidArguments(String)
}
