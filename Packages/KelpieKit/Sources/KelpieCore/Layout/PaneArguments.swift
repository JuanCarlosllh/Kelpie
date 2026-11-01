public struct NewTerminalRequest: Equatable, Sendable {
    public let pane: PaneID?
    public let launchArguments: [String: String]

    public init(pane: PaneID?, launchArguments: [String: String]) {
        self.pane = pane
        self.launchArguments = launchArguments
    }

    public init(arguments: [String: String]) throws(CommandError) {
        var rest = arguments
        try self.init(pane: rest.takeID("pane").map(PaneID.init), launchArguments: rest)
    }
}

public struct SplitRequest: Equatable, Sendable {
    public enum Content: Equatable, Sendable {
        case existing(TerminalID)
        case launch([String: String])
    }

    public let pane: PaneID?
    public let side: Side
    public let content: Content

    public init(pane: PaneID?, side: Side, content: Content) {
        self.pane = pane
        self.side = side
        self.content = content
    }

    public init(arguments: [String: String]) throws(CommandError) {
        var rest = arguments
        let side = try Side(argument: rest.removeValue(forKey: "direction"))
        let pane = try rest.takeID("pane").map(PaneID.init)
        guard let terminal = try rest.takeID("terminal") else {
            self.init(pane: pane, side: side, content: .launch(rest))
            return
        }
        guard rest.isEmpty else { throw .invalidArguments("terminal cannot be combined with launch arguments") }
        self.init(pane: pane, side: side, content: .existing(TerminalID(rawValue: terminal)))
    }
}

public struct MoveRequest: Equatable, Sendable {
    public let terminal: TerminalID
    public let pane: PaneID
    public let index: Int?

    public init(terminal: TerminalID, pane: PaneID, index: Int?) {
        self.terminal = terminal
        self.pane = pane
        self.index = index
    }

    public init(arguments: [String: String]) throws(CommandError) {
        try arguments.rejectUnknown(allowing: "terminal", "pane", "index")
        var rest = arguments
        guard let terminal = try rest.takeID("terminal") else { throw .invalidArguments("terminal is required") }
        guard let pane = try rest.takeID("pane") else { throw .invalidArguments("pane is required") }
        var index: Int?
        if let value = rest["index"] {
            guard let number = Int(value), number >= 0 else { throw .invalidArguments("index must be 0 or more") }
            index = number
        }
        self.init(terminal: TerminalID(rawValue: terminal), pane: PaneID(rawValue: pane), index: index)
    }
}

public struct ResizeRequest: Equatable, Sendable {
    public enum Change: Equatable, Sendable {
        case points(Double)
        case ratio(Double)
    }

    public static let defaultPoints = 10
    public static let pointRange = 1 ... 2000

    public let pane: PaneID?
    public let side: Side
    public let change: Change

    public init(pane: PaneID?, side: Side, change: Change) {
        self.pane = pane
        self.side = side
        self.change = change
    }

    public init(arguments: [String: String]) throws(CommandError) {
        try arguments.rejectUnknown(allowing: "direction", "pane", "amount", "ratio")
        var rest = arguments
        let side = try Side(argument: rest["direction"])
        let pane = try rest.takeID("pane").map(PaneID.init)
        switch (rest["amount"], rest["ratio"]) {
        case (.some, .some):
            throw .invalidArguments("pass amount or ratio, not both")
        case let (_, .some(value)):
            guard let ratio = Double(value), PaneLayout.ratioRange.contains(ratio) else { throw .invalidArguments("ratio must be 0.1 to 0.9") }
            self.init(pane: pane, side: side, change: .ratio(ratio))
        case let (amount, nil):
            let points = amount.map { Int($0) } ?? Self.defaultPoints
            guard let points, Self.pointRange.contains(points) else { throw .invalidArguments("amount must be 1 to 2000 points") }
            self.init(pane: pane, side: side, change: .points(Double(points)))
        }
    }
}

public enum TerminalSelection: Equatable, Sendable {
    case terminal(TerminalID)
    case offset(Int)

    public init(arguments: [String: String]) throws(CommandError) {
        try arguments.rejectUnknown(allowing: "terminal", "direction")
        var rest = arguments
        switch try (rest.takeID("terminal"), rest["direction"]) {
        case (.some, .some): throw .invalidArguments("pass terminal or direction, not both")
        case (nil, nil): throw .invalidArguments("terminal or direction is required")
        case let (.some(id), nil): self = .terminal(TerminalID(rawValue: id))
        case (nil, "previous"): self = .offset(-1)
        case (nil, "next"): self = .offset(1)
        case (nil, .some): throw .invalidArguments("direction must be previous or next")
        }
    }
}

public extension FocusTarget {
    init(arguments: [String: String]) throws(CommandError) {
        try arguments.rejectUnknown(allowing: "direction")
        switch arguments["direction"] {
        case nil: throw .invalidArguments("direction is required")
        case "previous": self = .previous
        case "next": self = .next
        case let value?:
            guard let side = Side(rawValue: value) else {
                throw .invalidArguments("direction must be left, right, up, down, previous or next")
            }
            self = .side(side)
        }
    }
}

public extension PaneID {
    static func target(in arguments: [String: String]) throws(CommandError) -> PaneID? {
        try arguments.rejectUnknown(allowing: "pane")
        var rest = arguments
        return try rest.takeID("pane").map(PaneID.init)
    }
}

extension Side {
    init(argument: String?) throws(CommandError) {
        guard let argument else { throw .invalidArguments("direction is required") }
        guard let side = Side(rawValue: argument) else { throw .invalidArguments("direction must be left, right, up or down") }
        self = side
    }
}

extension [String: String] {
    mutating func takeFlag(_ key: String) throws(CommandError) -> Bool {
        switch removeValue(forKey: key) {
        case nil, "false": false
        case "true": true
        default: throw .invalidArguments("\(key) must be true or false")
        }
    }

    mutating func takeID(_ key: String) throws(CommandError) -> Int? {
        guard let value = removeValue(forKey: key) else { return nil }
        guard let number = Int(value), number > 0 else { throw .invalidArguments("\(key) must be a \(key) ID from kelpie state") }
        return number
    }
}
