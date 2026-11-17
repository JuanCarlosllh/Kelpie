import Foundation
import KelpieCore
import Testing

struct AgentStatusTests {
    private let claude = AgentKind(rawValue: "claude")
    private let earlier = Date(timeIntervalSince1970: 1000)
    private let now = Date(timeIntervalSince1970: 2000)

    private func report(
        _ change: AgentChange, session: String = "one", process: Int32 = 10, detail: AgentDetail? = nil, toolUse: String? = nil,
    ) -> AgentReport {
        AgentReport(kind: claude, agentSession: session, processID: process, change: change, detail: detail, toolUse: toolUse)
    }

    private func status(_ state: AgentState, session: String = "one", process: Int32 = 10, detail: AgentDetail = AgentDetail()) -> AgentStatus {
        AgentStatus(kind: claude, state: state, since: earlier, processID: process, agentSession: session, detail: detail, started: earlier)
    }

    @Test func aFirstReportStartsTheStatusNow() {
        let next = AgentStatus.after(report(.running), current: nil, now: now)

        #expect(next == AgentStatus(kind: claude, state: .running, since: now, processID: 10, agentSession: "one", started: now))
    }

    @Test func aSessionStartRestartsTheClockAndOtherReportsKeepIt() {
        #expect(AgentStatus.after(report(.idle), current: status(.done), now: now)?.started == now)
        #expect(AgentStatus.after(report(.done), current: status(.running), now: now)?.started == earlier)
        #expect(AgentStatus.after(report(.running, session: "two"), current: status(.done), now: now)?.started == now)
    }

    /// A tool starts every few seconds, and the board must not show each one as a new state.
    @Test func aNewDetailInTheSameStateKeepsItsTime() {
        let next = AgentStatus.after(report(.working, detail: AgentDetail(tool: "Bash", target: "make")), current: status(.running), now: now)

        #expect(next?.state == .running)
        #expect(next?.since == earlier)
        #expect(next?.detail == AgentDetail(tool: "Bash", target: "make", toolAt: now))
    }

    /// The orchestrator reads it to decide the worker's next step, so a later report of the same turn must not lose it.
    @Test func aTurnsLastMessageStaysUntilTheNextTurn() {
        let message = "Done.\n\nShall I open the pull request?"
        let done = AgentStatus.after(
            AgentReport(kind: claude, agentSession: "one", processID: 10, change: .done, lastMessage: message), current: status(.running), now: now,
        )
        let settled = AgentStatus.after(report(.settled), current: done, now: now)
        let next = AgentStatus.after(report(.running, detail: AgentDetail(prompt: "yes")), current: settled, now: now)

        #expect(done?.lastMessage == message)
        #expect(settled?.lastMessage == message)
        #expect(next?.lastMessage == nil)
    }

    @Test func aLongLastMessageIsClipped() {
        let message = String(repeating: "a", count: AgentStatus.lastMessageLimit + 10)

        let done = AgentStatus.after(
            AgentReport(kind: claude, agentSession: "one", processID: 10, change: .done, lastMessage: message), current: status(.running), now: now,
        )

        #expect(done?.lastMessage?.count == AgentStatus.lastMessageLimit)
    }

    @Test func aPromptStartsAFreshDetail() {
        let current = status(.done, detail: AgentDetail(prompt: "old", tool: "Edit", target: "/a"))

        let next = AgentStatus.after(report(.running, detail: AgentDetail(prompt: "new")), current: current, now: now)

        #expect(next?.detail == AgentDetail(prompt: "new"))
    }

    @Test func aToolKeepsThePromptAndAnEventWithoutDetailKeepsTheTool() {
        let current = status(.running, detail: AgentDetail(prompt: "fix it"))

        let started = AgentStatus.after(report(.working, detail: AgentDetail(tool: "Read", target: "/a")), current: current, now: now)
        let ended = started.flatMap { AgentStatus.after(report(.working), current: $0, now: now.addingTimeInterval(5)) }

        #expect(started?.detail == AgentDetail(prompt: "fix it", tool: "Read", target: "/a", toolAt: now))
        #expect(ended?.detail == started?.detail)
    }

    /// The permission notification names no tool, so the pending tool stays beside the question.
    @Test func aQuestionKeepsThePendingToolAndGoesWithTheWait() {
        let current = status(.running, detail: AgentDetail(prompt: "p", tool: "Bash", target: "rm -rf build", toolAt: earlier))

        let asked = AgentStatus.after(report(.waiting, detail: AgentDetail(question: "Allow Bash?")), current: current, now: now)
        let answered = asked?.afterInput([0x0D], now: now)
        let done = asked.flatMap { AgentStatus.after(report(.done), current: $0, now: now) }

        #expect(asked?.detail == AgentDetail(prompt: "p", tool: "Bash", target: "rm -rf build", question: "Allow Bash?", toolAt: earlier))
        #expect(answered?.detail == AgentDetail(prompt: "p", tool: "Bash", target: "rm -rf build", toolAt: earlier))
        #expect(done?.detail.question == nil)
    }

    /// Claude Code also sends a permission notification for AskUserQuestion, and its generic text must not hide the question.
    @Test func aLaterNotificationKeepsTheQuestionAndChoicesOfTheWait() {
        let colours = AgentChoices(kind: .question, labels: ["Red", "Blue"])
        let permission = AgentChoices(kind: .permission, labels: ["Allow", "Always Allow", "Deny"])
        let asked = AgentStatus.after(
            report(.waiting, detail: AgentDetail(tool: "AskUserQuestion", question: "Colour?", choices: colours, toolUse: "ask")),
            current: status(.running, detail: AgentDetail(prompt: "p")),
            now: now,
        )

        let notified = asked.flatMap {
            AgentStatus.after(report(.waiting, detail: AgentDetail(question: "Needs permission", choices: permission)), current: $0, now: now)
        }
        let parallel = notified.flatMap { AgentStatus.after(report(.working, detail: AgentDetail(tool: "Read", toolUse: "read")), current: $0, now: now) }

        #expect(notified?.detail.question == "Colour?")
        #expect(notified?.detail.choices == colours)
        #expect(notified?.detail.asking == "ask")
        #expect(parallel?.detail.choices == colours)
        #expect(parallel?.detail.tool == "Read")
        #expect(parallel.flatMap { AgentStatus.after(report(.done), current: $0, now: now) }?.detail.choices == nil)
    }

    /// An answer the host cannot see, such as a click in the dialog, still ends the wait when the tool that asked goes on.
    @Test func theToolThatAskedEndsItsWaitAndOtherToolsDoNot() {
        let started = AgentStatus.after(report(.working, detail: AgentDetail(tool: "Edit", toolUse: "edit")), current: status(.running), now: now)
        let asked = started.flatMap { AgentStatus.after(report(.waiting, detail: AgentDetail(question: "Allow?")), current: $0, now: now) }

        let other = asked.flatMap { AgentStatus.after(report(.working, toolUse: "read"), current: $0, now: now) }
        let answered = other.flatMap { AgentStatus.after(report(.working, toolUse: "edit"), current: $0, now: now) }

        #expect(asked?.detail.asking == "edit")
        #expect(other?.state == .waiting)
        #expect(answered?.state == .running)
        #expect(answered?.detail.question == nil)
        #expect(answered?.detail.asking == nil)
        #expect(answered?.detail.tool == "Edit")
    }

    @Test func choicesNeedOptionsAndAtMostNine() {
        #expect(AgentChoices(kind: .question, labels: []) == nil)
        #expect(AgentChoices(kind: .question, labels: ["a", " "]) == nil)
        #expect(AgentChoices(kind: .question, labels: Array(repeating: "a", count: 10)) == nil)
        #expect(AgentChoices(kind: .question, labels: ["a\nb"])?.labels == ["a"])
    }

    /// A parallel tool that starts while a permission dialog is open must not hide the dialog.
    @Test func aWaitSurvivesAToolStart() {
        let current = status(.waiting, detail: AgentDetail(question: "Allow?"))

        let next = AgentStatus.after(report(.working, detail: AgentDetail(tool: "Read", target: "/a")), current: current, now: now)

        #expect(next?.state == .waiting)
        #expect(next?.since == earlier)
        #expect(next?.detail.tool == "Read")
    }

    @Test func anInterruptKeepsThePromptAndDropsTheQuestion() {
        let next = status(.waiting, detail: AgentDetail(prompt: "p", question: "Allow?")).afterInput([0x1B], now: now)

        #expect(next.state == .idle)
        #expect(next.detail == AgentDetail(prompt: "p"))
    }

    /// A repeated "running" from every tool must not reset the age the sidebar shows.
    @Test func theSameStateKeepsItsTimeAndANewStateStartsANewOne() {
        #expect(AgentStatus.after(report(.running), current: status(.running), now: now)?.since == earlier)
        #expect(AgentStatus.after(report(.done), current: status(.running), now: now) == AgentStatus(
            kind: claude, state: .done, since: now, processID: 10, agentSession: "one", started: earlier,
        ))
    }

    /// Resume needs where the agent started and its flags, whatever state change carried them.
    @Test func theFolderAndTheFlagsTravelWithTheStatus() {
        let report = AgentReport(kind: claude, agentSession: "one", processID: 10, change: .waiting, folder: "/work/app", options: ["--chrome"])

        let next = AgentStatus.after(report, current: nil, now: now)
        let answered = next?.afterInput([0x0D], now: now)

        #expect(next?.folder == "/work/app")
        #expect(next?.options == ["--chrome"])
        #expect(answered?.state == .running)
        #expect(answered?.folder == "/work/app")
        #expect(answered?.options == ["--chrome"])
    }

    /// `/clear` starts a new agent session in the same process, and its reports must not be lost.
    @Test func aNewSessionOfTheSameProcessReplacesTheStatus() {
        let next = AgentStatus.after(report(.idle, session: "two"), current: status(.running), now: now)

        #expect(next?.agentSession == "two")
        #expect(next?.state == .idle)
    }

    /// A `claude -p` that the agent starts in its own terminal must not take over the line of the agent.
    @Test(arguments: [AgentChange.idle, .running, .working, .waiting, .settled, .done, .ended])
    func anotherProcessIsIgnoredWhileAStatusExists(change: AgentChange) {
        let current = status(.running)

        #expect(AgentStatus.after(report(change, session: "nested", process: 99), current: current, now: now) == current)
    }

    @Test func anEndClearsOnlyTheCurrentSession() {
        #expect(AgentStatus.after(report(.ended), current: status(.done), now: now) == nil)
        #expect(AgentStatus.after(report(.ended, session: "old"), current: status(.idle, session: "new"), now: now) == status(.idle, session: "new"))
        #expect(AgentStatus.after(report(.ended), current: nil, now: now) == nil)
    }

    /// A parallel tool that finishes while a permission dialog is open must not hide the dialog.
    @Test(arguments: [
        (AgentState.waiting, AgentState.waiting),
        (.running, .running),
        (.idle, .running),
        (.done, .running),
    ])
    func workingKeepsAWaitingAgentWaiting(current: AgentState, expected: AgentState) {
        #expect(AgentStatus.after(report(.working), current: status(current), now: now)?.state == expected)
    }

    /// The idle notification only repairs a turn that an interrupt left running.
    @Test(arguments: [
        (AgentState.running, AgentState.done),
        (.waiting, .waiting),
        (.idle, .idle),
        (.done, .done),
    ])
    func settledMovesOnlyARunningAgentToDone(current: AgentState, expected: AgentState) {
        #expect(AgentStatus.after(report(.settled), current: status(current), now: now)?.state == expected)
    }

    @Test func settledWithNoAgentShowsNoAgent() {
        #expect(AgentStatus.after(report(.settled), current: nil, now: now) == nil)
    }

    /// No hook runs between a permission grant and the tool run, so the answer key is the only signal.
    @Test(arguments: [[0x0D], Array("1".utf8), Array("y".utf8)] as [[UInt8]])
    func aKeyFromTheUserAnswersAWaitingAgent(bytes: [UInt8]) {
        let next = status(.waiting).afterInput(bytes, now: now)

        #expect(next.state == .running)
        #expect(next.since == now)
    }

    /// Focus reports, arrows and pastes arrive while the user only looks at the tab or moves in a list.
    @Test(arguments: [Array("\u{1B}[I".utf8), Array("\u{1B}[O".utf8), Array("\u{1B}[A".utf8), Array("\u{1B}[200~text\u{1B}[201~".utf8), []] as [[UInt8]])
    func escapeSequencesDoNotAnswer(bytes: [UInt8]) {
        #expect(status(.waiting).afterInput(bytes, now: now) == status(.waiting))
    }

    @Test(arguments: [AgentState.idle, .running, .done])
    func inputChangesNothingWhenTheAgentIsNotWaiting(state: AgentState) {
        #expect(status(state).afterInput([0x0D], now: now) == status(state))
    }

    /// Claude Code runs no Stop hook after an interrupt, and Escape on a dialog interrupts the turn as well.
    @Test(arguments: [AgentState.running, .waiting], [[0x1B], [0x03]] as [[UInt8]])
    func escapeOrControlCInterruptsTheTurn(state: AgentState, bytes: [UInt8]) {
        let next = status(state).afterInput(bytes, now: now)

        #expect(next.state == .idle)
        #expect(next.since == now)
    }

    /// Claude Code turns on the kitty keyboard and modifyOtherKeys modes, so the same keys arrive as escape sequences.
    @Test(arguments: ["\u{1B}[27u", "\u{1B}[27;1u", "\u{1B}[27;1:1u", "\u{1B}[99;5u", "\u{1B}[99;5:1u", "\u{1B}[27;5;99~"])
    func encodedEscapeAndControlCInterruptTheTurn(sequence: String) {
        #expect(status(.running).afterInput(Array(sequence.utf8), now: now).state == .idle)
    }

    @Test(arguments: ["\u{1B}[13u", "\u{1B}[13;1u", "\u{1B}[121u"])
    func encodedReturnAndTextAnswerAWaitingAgent(sequence: String) {
        #expect(status(.waiting).afterInput(Array(sequence.utf8), now: now).state == .running)
    }

    /// A release, a modified Escape or a paste is no answer and no interrupt.
    @Test(arguments: ["\u{1B}[27;1:3u", "\u{1B}[27;2u", "\u{1B}[99;1u;", "\u{1B}[200~1;2u\u{1B}[201~", "\u{1B}[27;5;98~", "\u{1B}[;u"])
    func otherSequencesChangeNothing(sequence: String) {
        #expect(status(.running).afterInput(Array(sequence.utf8), now: now) == status(.running))
        #expect(status(.waiting).afterInput(Array(sequence.utf8), now: now) == status(.waiting))
    }

    @Test(arguments: [AgentState.idle, .done], [[0x1B], [0x03]] as [[UInt8]])
    func anInterruptKeyChangesNothingBetweenTurns(state: AgentState, bytes: [UInt8]) {
        #expect(status(state).afterInput(bytes, now: now) == status(state))
    }

    @Test func theMostUrgentStateIsWaitingThenRunningThenDoneThenIdle() {
        #expect(AgentState.allCases.sorted(by: >) == [.waiting, .running, .done, .idle])
        #expect([AgentState.done, .idle, .running].max() == .running)
    }

    @Test func aKindEncodesAsItsName() throws {
        let data = try JSONEncoder().encode(claude)

        #expect(String(data: data, encoding: .utf8) == "\"claude\"")
    }
}
