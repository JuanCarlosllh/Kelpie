import KelpieCore

enum HistoryStep {
    case back
    case forward

    /// AppKit numbers the side buttons 3 and 4.
    init?(sideButton number: Int) {
        switch number {
        case 3: self = .back
        case 4: self = .forward
        default: return nil
        }
    }

    var command: CommandDescriptor {
        self == .back ? .goBack : .goForward
    }
}
