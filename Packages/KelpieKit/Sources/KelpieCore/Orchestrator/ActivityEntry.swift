import Foundation

/// One line of the activity of a worker, or of the orchestrator as a whole: what happened, and who did it.
public struct ActivityEntry: Codable, Equatable, Sendable {
    public static let limit = 200

    public enum Actor: String, Codable, Sendable {
        case you, orchestrator, worker, kelpie
    }

    public let time: Date
    public let actor: Actor
    public let line: String
    public let detail: String?

    public init(actor: Actor, line: String, detail: String? = nil, at time: Date) {
        self.time = time
        self.actor = actor
        self.line = line
        self.detail = detail
    }

    private enum CodingKeys: String, CodingKey {
        case time, actor, line, detail
    }

    /// The time travels as ISO 8601 text, as the other answers of the socket give theirs.
    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let text = try container.decode(String.self, forKey: .time)
        guard let time = try? Date(text, strategy: .iso8601) else {
            throw DecodingError.dataCorruptedError(forKey: .time, in: container, debugDescription: "time must be ISO 8601")
        }
        self.time = time
        actor = try container.decode(Actor.self, forKey: .actor)
        line = try container.decode(String.self, forKey: .line)
        detail = try container.decodeIfPresent(String.self, forKey: .detail)
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(time.formatted(.iso8601), forKey: .time)
        try container.encode(actor, forKey: .actor)
        try container.encode(line, forKey: .line)
        try container.encodeIfPresent(detail, forKey: .detail)
    }

    /// The events of a worker that leaves the list are recorded with `left`, because its own activity leaves with it.
    public static func event(_ event: WorkerEvent, lastMessage: String?, at time: Date) -> Self? {
        let details = event.details
        switch event.kind {
        case .turnFinished:
            return Self(actor: .worker, line: "Finished its turn", detail: lastMessage.flatMap(firstLine), at: time)
        case .question:
            return Self(actor: .worker, line: "Asked a question", detail: details["options"].map { "\($0) options" }, at: time)
        case .approval:
            let line = details["decision"] == "granted" ? "Granted the approval" : "Refused the approval"
            return Self(actor: .you, line: line, detail: details["note"], at: time)
        case .merged:
            return Self(actor: .kelpie, line: "Pull request #\(details["number"] ?? "?")\(details["project"].map { " of \($0)" } ?? "") merged", at: time)
        case .handover:
            return Self(actor: .you, line: "Handed it over from New Worker", detail: details["workflow"], at: time)
        case .clone:
            let verb = details["decision"] == "granted" ? "Allowed" : "Refused"
            return Self(actor: .you, line: "\(verb) the clone of \(details["url"] ?? "a repository")", detail: details["project"], at: time)
        case .stalled:
            return Self(actor: .kelpie, line: "Stalled", detail: "Nothing moved it on after its turn ended", at: time)
        case .companion:
            return Self(
                actor: .kelpie,
                line: "Edited files in \(details["project"] ?? "another checkout")",
                detail: details["branch"] ?? details["folder"],
                at: time,
            )
        case .ended, .stopped, .removed:
            return nil
        }
    }

    public static func left(_ kind: WorkerEvent.Kind, branch: String, at time: Date) -> Self {
        switch kind {
        case .stopped: Self(actor: .orchestrator, line: "Stopped the worker on \(branch)", at: time)
        case .removed: Self(actor: .orchestrator, line: "Removed the worker on \(branch) and its worktree", at: time)
        default: Self(actor: .kelpie, line: "The worker on \(branch) ended", at: time)
        }
    }

    public static func started(workflow: String?, at time: Date) -> Self {
        Self(actor: .orchestrator, line: "Started the worker", detail: workflow, at: time)
    }

    public static func step(_ name: String, at time: Date) -> Self {
        Self(actor: .orchestrator, line: "Moved to step \(name)", at: time)
    }

    /// Only a slash command is kept, so the record holds no prompt text.
    public static func sent(_ text: String, at time: Date) -> Self {
        let command = text.split(whereSeparator: \.isWhitespace).first.map(String.init).flatMap { $0.hasPrefix("/") ? $0 : nil }
        return Self(actor: .orchestrator, line: "Sent a message", detail: command, at: time)
    }

    public static func interrupted(at time: Date) -> Self {
        Self(actor: .orchestrator, line: "Interrupted the worker", at: time)
    }

    public static func askedApproval(_ summary: String, at time: Date) -> Self {
        Self(actor: .orchestrator, line: "Asked you to approve", detail: firstLine(summary), at: time)
    }

    public static func answered(option: Int, at time: Date) -> Self {
        Self(actor: .orchestrator, line: "Answered the question with option \(option)", at: time)
    }

    public static func pullRequestOpened(_ number: Int, of project: String? = nil, at time: Date) -> Self {
        Self(actor: .kelpie, line: "Pull request #\(number)\(project.map { " of \($0)" } ?? "") opened", at: time)
    }

    public static func cloneRequested(_ url: String, reason: String, at time: Date) -> Self {
        Self(actor: .orchestrator, line: "Asked to clone \(url)", detail: firstLine(reason), at: time)
    }

    public static func launched(at time: Date) -> Self {
        Self(actor: .kelpie, line: "Kelpie started", at: time)
    }

    private static func firstLine(_ text: String) -> String? {
        text.split(whereSeparator: \.isNewline).lazy.map { $0.trimmingCharacters(in: .whitespaces) }.first { !$0.isEmpty }
    }
}

/// The entries of one calendar day, newest first.
public struct ActivityDay: Equatable, Sendable {
    public let start: Date
    public internal(set) var entries: [ActivityEntry]
}

public extension [ActivityEntry] {
    mutating func append(_ entry: ActivityEntry, keepingAtMost limit: Int) {
        append(entry)
        if count > limit { removeFirst(count - limit) }
    }

    /// Entries are appended as they happen, so reversing them puts the newest first.
    func newestFirstByDay(in calendar: Calendar) -> [ActivityDay] {
        var days: [ActivityDay] = []
        for entry in reversed() {
            let start = calendar.startOfDay(for: entry.time)
            if days.last?.start == start {
                days[days.count - 1].entries.append(entry)
            } else {
                days.append(ActivityDay(start: start, entries: [entry]))
            }
        }
        return days
    }
}
