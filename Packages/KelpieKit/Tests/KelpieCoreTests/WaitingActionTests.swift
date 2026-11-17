import Foundation
import KelpieCore
import Testing

/// A notification answers the wait without opening Kelpie: an approval with Grant or Refuse, a short prompt with its options.
struct WaitingActionTests {
    private let terminal = TerminalID(rawValue: 4)
    private let since = Date(timeIntervalSince1970: 1000)

    @Test func anApprovalOffersGrantAndRefuse() {
        let item = WaitingItem(kind: .approval, terminal: terminal, since: since, text: "Plan ready")

        #expect(WaitingAction.offered(for: item).map(\.title) == ["Grant", "Refuse"])
        #expect(WaitingAction.offered(for: item).map(\.action) == [.grant, .refuse])
    }

    @Test func aPromptOffersItsOptionsInOrder() {
        let item = WaitingItem(kind: .agent, terminal: terminal, since: since, text: "Allow Bash?", choices: ["Yes", "Yes, always", "No"])

        #expect(WaitingAction.offered(for: item).map(\.title) == ["Yes", "Yes, always", "No"])
        #expect(WaitingAction.offered(for: item).map(\.action) == [.answer(1), .answer(2), .answer(3)])
    }

    /// The options menu of a notification holds only a few, so a long list sends the user to Kelpie.
    @Test func aLongOrEmptyPromptOffersNothing() {
        let long = WaitingItem(kind: .agent, terminal: terminal, since: since, text: "Pick", choices: ["1", "2", "3", "4", "5"])
        let open = WaitingItem(kind: .agent, terminal: terminal, since: since, text: "What next?")

        #expect(WaitingAction.offered(for: long).isEmpty)
        #expect(WaitingAction.offered(for: open).isEmpty)
    }

    @Test(arguments: [WaitingAction.grant, .refuse, .answer(1), .answer(4)])
    func anActionSurvivesItsIdentifier(action: WaitingAction) {
        #expect(WaitingAction(identifier: action.identifier) == action)
    }

    @Test func aWaitingAgentCarriesTheLabelsOfItsChoices() {
        let status = AgentStatus(
            kind: AgentKind(rawValue: "claude"), state: .waiting, since: since, processID: 1, agentSession: "a",
            detail: AgentDetail(question: "Allow?", choices: AgentChoices(kind: .permission, labels: ["Yes", "No"])),
        )

        #expect(WaitingItem.all(agents: [terminal: status], approvals: [:]).first?.choices == ["Yes", "No"])
    }
}
