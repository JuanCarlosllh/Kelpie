import KelpieCore
@testable import KelpieUI
import Testing

struct CloseTextTests {
    private static let claude = AgentKind(rawValue: "claude")

    /// An idle agent stops nothing that runs, but its session ends with the tab.
    @Test(arguments: [
        (CloseRisk.program("npm"), "npm is running. Closing the tab stops it."),
        (.agent(claude, .running), "Claude is working. Closing the tab stops it."),
        (.agent(claude, .waiting), "Claude is waiting for your answer. Closing the tab stops it."),
        (.agent(claude, .idle), "Claude is open. Closing the tab ends its session."),
        (.agent(claude, .done), "Claude is open. Closing the tab ends its session."),
    ])
    func oneTabSaysWhatClosingItStops(risk: CloseRisk, details: String) {
        #expect(CloseText.tab("server", risk) == CloseText(message: "Close the tab “server”?", details: details, button: "Close"))
    }

    @Test func otherTabsListEachProgramWithItsTabTitle() {
        let text = CloseText.otherTabs([("server", .program("npm")), ("review", .agent(Self.claude, .idle))])

        #expect(text.message == "Close the other tabs?")
        #expect(text.details == "npm in “server”\nClaude in “review”\n\nClosing the tabs stops them.")
        #expect(text.button == "Close Tabs")
    }

    @Test func removingAProjectNamesItAndWhatRunsInIt() {
        let text = CloseText.project("kelpie", [("server", .program("npm"))])

        #expect(text.message == "Remove the project “kelpie”?")
        #expect(text.details == "npm in “server”\n\nRemoving the project closes its terminals and stops it.")
        #expect(text.button == "Remove")
    }
}
