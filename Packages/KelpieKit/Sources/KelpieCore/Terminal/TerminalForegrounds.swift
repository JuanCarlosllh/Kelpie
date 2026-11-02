/// The program each tab runs in front of its shell. A host from an older build reports none.
public struct TerminalForegrounds: Equatable, Sendable {
    public private(set) var names: [TerminalID: String] = [:]

    public init() {}

    public mutating func apply(_ update: SessionUpdate, to id: TerminalID) {
        switch update {
        case let .foreground(name): names[id] = name
        case .lost: names[id] = nil
        case .agent: break
        }
    }

    public mutating func forget(_ id: TerminalID) {
        names[id] = nil
    }
}
