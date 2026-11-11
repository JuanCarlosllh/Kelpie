import Foundation

/// A question choice that a worker waits on, which the orchestrator may answer. Permission prompts stay with the user.
public struct WorkerQuestion: Codable, Equatable, Sendable {
    public let terminal: TerminalID
    public let question: String?
    public let options: [String]
    /// Names the wait, so an answer meant for an earlier question fails.
    public let wait: Int64

    public init(terminal: TerminalID, question: String?, options: [String], wait: Int64) {
        self.terminal = terminal
        self.question = question
        self.options = options
        self.wait = wait
    }

    public init?(_ status: AgentStatus?, of terminal: TerminalID) {
        guard let status, status.state == .waiting, let choices = status.detail.choices, choices.kind == .question else { return nil }
        self.init(terminal: terminal, question: status.detail.question, options: choices.labels, wait: Self.wait(of: status))
    }

    public static func wait(of status: AgentStatus) -> Int64 {
        Int64((status.since.timeIntervalSince1970 * 1000).rounded())
    }

    /// Once per wait, also when its choices arrive after the wait began.
    public static func asked(_ current: AgentStatus?, after previous: AgentStatus?, of terminal: TerminalID) -> WorkerEvent? {
        guard let question = WorkerQuestion(current, of: terminal), WorkerQuestion(previous, of: terminal)?.wait != question.wait else { return nil }
        return WorkerEvent(.question, terminal: terminal, details: ["options": String(question.options.count), "wait": String(question.wait)])
    }
}

/// The orchestrator answers only a question choice of its own worker, and only while that wait is open.
public struct WorkerAnswerRequest: Equatable, Sendable {
    public let terminal: TerminalID
    public let option: Int
    public let wait: Int64?

    public init(arguments: [String: String]) throws(CommandError) {
        let target = try WorkerTarget(arguments: arguments, allowing: "option", "wait")
        guard let text = arguments["option"], let option = Int(text), (1 ... AgentChoices.limit).contains(option) else {
            throw .invalidArguments("option must be the number of an option from kelpie worker questions, from 1 to \(AgentChoices.limit)")
        }
        if let text = arguments["wait"] {
            guard let wait = Int64(text) else { throw .invalidArguments("wait must be the wait of a question from kelpie worker questions") }
            self.wait = wait
        } else {
            wait = nil
        }
        terminal = target.terminal
        self.option = option
    }

    public func choices(in status: AgentStatus?) throws(CommandError) -> AgentChoices {
        let worker = "the worker in terminal \(terminal.rawValue)"
        guard let status else { throw .invalidArguments("\(worker) has no agent") }
        guard status.state == .waiting else {
            throw .invalidArguments("\(worker) no longer waits on a question, so the user or the agent already answered it")
        }
        if let wait, wait != WorkerQuestion.wait(of: status) {
            throw .invalidArguments("\(worker) now waits on another question, see kelpie worker questions")
        }
        guard let choices = status.detail.choices else {
            throw .invalidArguments("\(worker) waits on a prompt that only the user can answer in its terminal")
        }
        guard choices.kind == .question else { throw .invalidArguments("\(worker) waits on a permission prompt, which only the user answers") }
        guard choices.labels.indices.contains(option - 1) else {
            throw .invalidArguments("the question of \(worker) has options 1 to \(choices.labels.count), not \(option)")
        }
        return choices
    }
}
