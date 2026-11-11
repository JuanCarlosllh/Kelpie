import Foundation
import KelpieCore
import Testing

struct WaitingNoticesTests {
    private let launched = Date(timeIntervalSince1970: 1000)

    private func agent(_ state: AgentState, at seconds: TimeInterval = 1100, question: String? = "Allow Bash?") -> AgentStatus {
        AgentStatus(
            kind: AgentKind(rawValue: "claude"), state: state, since: Date(timeIntervalSince1970: seconds), processID: 10, agentSession: "one",
            detail: state == .waiting ? AgentDetail(question: question) : AgentDetail(prompt: "go"),
        )
    }

    private func approval(at seconds: TimeInterval = 1200) -> PendingApproval {
        PendingApproval(summary: "Plan ready", raised: Date(timeIntervalSince1970: seconds))
    }

    private func id(_ number: Int) -> TerminalID {
        TerminalID(rawValue: number)
    }

    @Test func theBadgeCountsWaitingAgentsAndPendingApprovals() {
        let items = WaitingItem.all(
            agents: [id(1): agent(.waiting), id(2): agent(.running), id(3): agent(.done), id(4): agent(.waiting, at: 1050)],
            approvals: [id(4): approval(), id(5): approval(at: 1010)],
        )

        #expect(items.count == 4)
        #expect(items.map(\.terminal) == [id(5), id(4), id(1), id(4)])
        #expect(items.first == WaitingItem(kind: .approval, terminal: id(5), since: Date(timeIntervalSince1970: 1010), text: "Plan ready"))
        #expect(WaitingItem.all(agents: [id(2): agent(.idle)], approvals: [:]).isEmpty)
    }

    @Test func aNewWaitNotifiesOnceWhileKelpieIsInTheBackground() {
        var notices = WaitingNotices(launched: launched)
        let waits = WaitingItem.all(agents: [id(1): agent(.waiting)], approvals: [id(2): approval()])

        #expect(notices.new(in: waits, isActive: false, isOn: true) == waits)
        #expect(notices.new(in: waits, isActive: false, isOn: true).isEmpty)
    }

    @Test func aQuestionThatArrivesLaterInTheSameWaitNotifiesNothingMore() {
        var notices = WaitingNotices(launched: launched)

        _ = notices.new(in: WaitingItem.all(agents: [id(1): agent(.waiting, question: nil)], approvals: [:]), isActive: false, isOn: true)

        #expect(notices.new(in: WaitingItem.all(agents: [id(1): agent(.waiting)], approvals: [:]), isActive: false, isOn: true).isEmpty)
    }

    @Test func aWaitSeenWhileKelpieIsActiveOrNotificationsAreOffNeverNotifiesLater() {
        var notices = WaitingNotices(launched: launched)
        let first = WaitingItem.all(agents: [id(1): agent(.waiting)], approvals: [:])
        let second = WaitingItem.all(agents: [id(1): agent(.waiting)], approvals: [id(2): approval()])

        #expect(notices.new(in: first, isActive: true, isOn: true).isEmpty)
        #expect(notices.new(in: second, isActive: false, isOn: false).isEmpty)
        #expect(notices.new(in: second, isActive: false, isOn: true).isEmpty)
    }

    @Test func waitsFromBeforeTheLaunchStayQuiet() {
        var notices = WaitingNotices(launched: launched)
        let restored = WaitingItem.all(agents: [id(1): agent(.waiting, at: 900)], approvals: [id(2): approval(at: 950)])

        #expect(notices.new(in: restored, isActive: false, isOn: true).isEmpty)
    }

    @Test func theNextWaitOfTheSameAgentNotifiesAgain() {
        var notices = WaitingNotices(launched: launched)
        _ = notices.new(in: WaitingItem.all(agents: [id(1): agent(.waiting)], approvals: [:]), isActive: false, isOn: true)
        _ = notices.new(in: WaitingItem.all(agents: [id(1): agent(.running, at: 1150)], approvals: [:]), isActive: false, isOn: true)

        let next = WaitingItem.all(agents: [id(1): agent(.waiting, at: 1160)], approvals: [:])

        #expect(notices.new(in: next, isActive: false, isOn: true) == next)
    }

    @Test func notificationsAreOnUntilTheSettingTurnsThemOff() throws {
        #expect(WaitingNotices.isOn(SettingValues()))
        #expect(try !WaitingNotices.isOn(SettingValues().setting("general.notify-waiting", to: "false")))
    }
}
