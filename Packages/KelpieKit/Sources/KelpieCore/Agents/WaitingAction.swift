/// A button on a waiting notification, which answers without opening Kelpie.
public enum WaitingAction: Equatable, Sendable {
    case grant
    case refuse
    /// The option as its digit picks it, from 1.
    case answer(Int)

    /// A notification's options menu holds a few, so a longer list sends the user to Kelpie instead.
    public static let mostAnswers = 4

    public static func offered(for item: WaitingItem) -> [(action: WaitingAction, title: String)] {
        switch item.kind {
        case .approval:
            return [(.grant, "Grant"), (.refuse, "Refuse")]
        case .agent:
            guard item.choices.count <= mostAnswers else { return [] }
            return item.choices.enumerated().map { (.answer($0.offset + 1), $0.element) }
        }
    }

    public var identifier: String {
        switch self {
        case .grant: "grant"
        case .refuse: "refuse"
        case let .answer(option): "answer-\(option)"
        }
    }

    public init?(identifier: String) {
        switch identifier {
        case "grant": self = .grant
        case "refuse": self = .refuse
        default:
            guard identifier.hasPrefix("answer-"), let option = Int(identifier.dropFirst("answer-".count)), option > 0 else { return nil }
            self = .answer(option)
        }
    }
}
