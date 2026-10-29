public enum TerminalError: Error, Equatable {
    case unknown(TerminalID)
    case noTerminal
    case launchFailed
    case unavailable
    case terminating
    case spaceRemoved
}
