import Foundation

/// Something that waits on the user: an agent's prompt, or an approval that the orchestrator raised.
public struct WaitingItem: Equatable, Sendable {
    public enum Kind: String, Sendable {
        case agent, approval
    }

    public let kind: Kind
    public let terminal: TerminalID
    public let since: Date
    /// The question or the approval's summary, which never reaches the log.
    public let text: String?
    /// The labels of a waiting agent's options, in the order its keys pick them.
    public let choices: [String]

    public init(kind: Kind, terminal: TerminalID, since: Date, text: String?, choices: [String] = []) {
        self.kind = kind
        self.terminal = terminal
        self.since = since
        self.text = text
        self.choices = choices
    }

    /// What the title bar badge counts, the longest wait first. A worker that waits and holds an approval counts twice.
    public static func all(agents: [TerminalID: AgentStatus], approvals: [TerminalID: PendingApproval]) -> [WaitingItem] {
        let waits = agents.compactMap { terminal, status -> WaitingItem? in
            guard status.state == .waiting else { return nil }
            return WaitingItem(
                kind: .agent,
                terminal: terminal,
                since: status.since,
                text: status.detail.question,
                choices: status.detail.choices?.labels ?? [],
            )
        }
        let asked = approvals.map { WaitingItem(kind: .approval, terminal: $0.key, since: $0.value.raised, text: $0.value.summary) }
        return (waits + asked).sorted { ($0.since, $0.terminal.rawValue, $0.kind.rawValue) < ($1.since, $1.terminal.rawValue, $1.kind.rawValue) }
    }
}

/// Which waits become a system notification: each once, only one that began after the launch while Kelpie is not active.
public struct WaitingNotices: Sendable {
    private struct Key: Hashable {
        let kind: WaitingItem.Kind
        let terminal: TerminalID
        let since: Date
    }

    private let launched: Date
    private var seen: Set<Key> = []

    public init(launched: Date) {
        self.launched = launched
    }

    public static func isOn(_ values: SettingValues) -> Bool {
        (values.effective(SettingDescriptor.notifyWaiting.key) ?? SettingDescriptor.notifyWaiting.fallback) == .bool(true)
    }

    /// A wait seen while Kelpie is active or the setting is off stays quiet for good, so switching away never replays it.
    public mutating func new(in items: [WaitingItem], isActive: Bool, isOn: Bool) -> [WaitingItem] {
        let fresh = items.filter { !seen.contains(Self.key($0)) }
        seen = Set(items.map(Self.key))
        guard isOn, !isActive else { return [] }
        return fresh.filter { $0.since >= launched }
    }

    private static func key(_ item: WaitingItem) -> Key {
        Key(kind: item.kind, terminal: item.terminal, since: item.since)
    }
}

/// Posts a system notification for a wait. A click opens the place where the user answers it.
@MainActor
public protocol WaitingNotifying: AnyObject {
    func notify(_ item: WaitingItem, place: String)
}
