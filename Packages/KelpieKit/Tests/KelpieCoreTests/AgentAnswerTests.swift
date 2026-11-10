import Foundation
import KelpieCore
import Testing

struct AgentAnswerTests {
    private let since = Date(timeIntervalSince1970: 1000)
    private let now = Date(timeIntervalSince1970: 2000)

    private func waiting(_ state: AgentState = .waiting) -> AgentStatus {
        AgentStatus(
            kind: AgentKind(rawValue: "claude"),
            state: state,
            since: since,
            processID: 10,
            agentSession: "one",
            detail: AgentDetail(tool: "Edit", question: "Allow?", choices: AgentChoices(kind: .permission, labels: ["Allow", "Deny"]), asking: "e"),
        )
    }

    private func answer(session: String = "one", since: Date? = nil, keys: [UInt8] = [0x31], next: AgentState = .running) -> AgentAnswer {
        AgentAnswer(agentSession: session, since: since ?? self.since, reply: AgentReply(keys: keys, next: next))
    }

    @Test func anAnswerForTheOpenWaitEndsItAndDropsTheQuestion() {
        let next = waiting().after(answer(), now: now)

        #expect(next?.state == .running)
        #expect(next?.since == now)
        #expect(next?.detail == AgentDetail(tool: "Edit"))
        #expect(waiting().after(answer(since: since.addingTimeInterval(0.0004), next: .idle), now: now)?.state == .idle)
    }

    @Test func anAnswerForAnotherWaitOrStateIsRefused() {
        #expect(waiting().after(answer(session: "two"), now: now) == nil)
        #expect(waiting().after(answer(since: since.addingTimeInterval(-1)), now: now) == nil)
        #expect(waiting(.running).after(answer(), now: now) == nil)
        #expect(waiting().after(answer(next: .waiting), now: now) == nil)
        #expect(waiting().after(answer(next: .done), now: now) == nil)
        #expect(waiting().after(answer(keys: []), now: now) == nil)
    }

    @Test func theRequestNamesATerminalAndAnOptionTheBoardCanShow() throws {
        let request = try AgentAnswerRequest(arguments: ["terminal": "4", "option": "2"])

        #expect(request.terminal == TerminalID(rawValue: 4))
        #expect(request.option == 2)
    }

    @Test(arguments: [
        ["option": "1"],
        ["terminal": "4"],
        ["terminal": "4", "option": "0"],
        ["terminal": "4", "option": "10"],
        ["terminal": "x", "option": "1"],
        ["terminal": "4", "option": "1", "text": "y"],
    ])
    func aRequestWithoutATerminalOrAShownOptionFails(arguments: [String: String]) {
        #expect(throws: CommandError.self) { try AgentAnswerRequest(arguments: arguments) }
    }
}
