import KelpieCore

enum HistoryStep {
    case back
    case forward

    var command: CommandDescriptor {
        self == .back ? .goBack : .goForward
    }
}
