import Foundation
import KelpieCore
import Testing

struct WorkerQuestionTests {
    private let since = Date(timeIntervalSince1970: 1_762_850_000.123)
    private let terminal = TerminalID(rawValue: 7)

    private func agent(
        _ state: AgentState,
        _ kind: AgentChoices.Kind? = .question,
        labels: [String] = ["Postgres", "SQLite", "Both"],
        since: Date? = nil,
    ) -> AgentStatus {
        let choices = kind.flatMap { AgentChoices(kind: $0, labels: labels) }
        let detail = state == .waiting ? AgentDetail(question: "Which database?", choices: choices) : AgentDetail(prompt: "go")
        return AgentStatus(
            kind: AgentKind(rawValue: "claude"), state: state, since: since ?? self.since, processID: 10, agentSession: "one", detail: detail,
        )
    }

    @Test func aWorkerThatStartsWaitingOnAQuestionWakesTheOrchestratorWithItsOptionCountAndWait() {
        let event = WorkerQuestion.asked(agent(.waiting), after: agent(.running), of: terminal)

        #expect(event?.line == "question terminal=7 options=3 wait=1762850000123")
    }

    @Test func theSameWaitAsksOnceEvenWhenItsDetailChanges() {
        let first = agent(.waiting, nil)
        let later = agent(.waiting)

        #expect(WorkerQuestion.asked(later, after: first, of: terminal) != nil)
        #expect(WorkerQuestion.asked(later, after: later, of: terminal) == nil)
        #expect(WorkerQuestion.asked(agent(.waiting, since: since.addingTimeInterval(5)), after: later, of: terminal) != nil)
    }

    @Test func permissionPromptsAndPromptsWithoutChoicesStayWithTheUser() {
        #expect(WorkerQuestion.asked(agent(.waiting, .permission, labels: ["Allow", "Always Allow", "Deny"]), after: nil, of: terminal) == nil)
        #expect(WorkerQuestion.asked(agent(.waiting, nil), after: nil, of: terminal) == nil)
        #expect(WorkerQuestion.asked(agent(.running), after: nil, of: terminal) == nil)
        #expect(WorkerQuestion.asked(nil, after: agent(.waiting), of: terminal) == nil)
    }

    @Test func theQuestionsListGivesTheTextOptionsAndWait() {
        let question = WorkerQuestion(agent(.waiting), of: terminal)

        #expect(question == WorkerQuestion(terminal: terminal, question: "Which database?", options: ["Postgres", "SQLite", "Both"], wait: 1_762_850_000_123))
        #expect(WorkerQuestion(agent(.waiting, .permission), of: terminal) == nil)
        #expect(WorkerQuestion(agent(.idle), of: terminal) == nil)
    }
}

struct WorkerAnswerTests {
    private let since = Date(timeIntervalSince1970: 1_762_850_000.123)

    private func agent(_ state: AgentState, _ kind: AgentChoices.Kind? = .question, since: Date? = nil) -> AgentStatus {
        let choices = kind.flatMap { AgentChoices(kind: $0, labels: ["Postgres", "SQLite", "Both"]) }
        let detail = state == .waiting ? AgentDetail(question: "Which database?", choices: choices) : AgentDetail(prompt: "go")
        return AgentStatus(
            kind: AgentKind(rawValue: "claude"), state: state, since: since ?? self.since, processID: 10, agentSession: "one", detail: detail,
        )
    }

    private func request(_ option: String = "2", wait: String? = nil) throws -> WorkerAnswerRequest {
        var arguments = ["terminal": "7", "option": option]
        arguments["wait"] = wait
        return try WorkerAnswerRequest(arguments: arguments)
    }

    private func failure(_ request: WorkerAnswerRequest, _ status: AgentStatus?) -> String? {
        do {
            _ = try request.choices(in: status)
            return nil
        } catch let .invalidArguments(reason) {
            return reason
        } catch {
            return String(describing: error)
        }
    }

    @Test func aQuestionChoiceOfTheOpenWaitIsAnswered() throws {
        #expect(try request().choices(in: agent(.waiting)).labels == ["Postgres", "SQLite", "Both"])
        #expect(try request(wait: "1762850000123").choices(in: agent(.waiting)).kind == .question)
    }

    @Test func permissionPromptsAndPromptsWithoutChoicesAreTheUsers() throws {
        #expect(try failure(request(), agent(.waiting, .permission))
            == "the worker in terminal 7 waits on a permission prompt, which only the user answers")
        #expect(try failure(request(), agent(.waiting, nil))
            == "the worker in terminal 7 waits on a prompt that only the user can answer in its terminal")
        #expect(try failure(request("4"), agent(.waiting)) == "the question of the worker in terminal 7 has options 1 to 3, not 4")
        #expect(try failure(request(), nil) == "the worker in terminal 7 has no agent")
    }

    @Test func aLateAnswerFailsAndTypesNothing() throws {
        #expect(try failure(request(), agent(.running))
            == "the worker in terminal 7 no longer waits on a question, so the user or the agent already answered it")
        #expect(try failure(request(wait: "1762850000123"), agent(.waiting, since: since.addingTimeInterval(4)))
            == "the worker in terminal 7 now waits on another question, see kelpie worker questions")
        #expect(try failure(request(wait: "1762850000123"), agent(.waiting, .permission, since: since.addingTimeInterval(4)))?
            .contains("another question") == true)
    }

    @Test(arguments: [
        ["terminal": "7"],
        ["terminal": "7", "option": "0"],
        ["terminal": "7", "option": "10"],
        ["terminal": "7", "option": "1", "wait": "soon"],
        ["terminal": "7", "option": "1", "text": "y"],
        ["option": "1"],
    ])
    func aRequestNamesAWorkerAndAnOption(arguments: [String: String]) {
        #expect(throws: CommandError.self) { try WorkerAnswerRequest(arguments: arguments) }
    }
}
