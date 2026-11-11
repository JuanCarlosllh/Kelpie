import Foundation

/// What wakes the orchestrator. `kelpie wait` prints each as one line: the kind, `terminal=N` for a worker's event, then the details by key.
public struct WorkerEvent: Codable, Equatable, Sendable {
    public enum Kind: String, Codable, Sendable {
        case turnFinished = "turn-finished"
        case ended
        case stopped
        case approval
        case question
        case handover
        case clone
    }

    public let kind: Kind
    public let terminal: TerminalID?
    public let details: [String: String]

    public init(_ kind: Kind, terminal: TerminalID?, details: [String: String] = [:]) {
        self.kind = kind
        self.terminal = terminal
        self.details = details
    }

    /// A value that is empty or holds a space, a quote or an equals sign is written as a JSON string.
    public var line: String {
        let fields = (terminal.map { ["terminal=\($0.rawValue)"] } ?? []) + details.sorted { $0.key < $1.key }.map { "\($0.key)=\(Self.quoted($0.value))" }
        return ([kind.rawValue] + fields).joined(separator: " ")
    }

    private static func quoted(_ value: String) -> String {
        let plain = !value.isEmpty && !value.contains { $0.isWhitespace || $0 == "\"" || $0 == "=" || $0.isNewline }
        guard !plain else { return value }
        let encoder = JSONEncoder()
        encoder.outputFormatting = .withoutEscapingSlashes
        return (try? encoder.encode(value)).flatMap { String(bytes: $0, encoding: .utf8) } ?? "\"\""
    }
}
