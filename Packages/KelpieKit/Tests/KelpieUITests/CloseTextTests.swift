import AppKit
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
        #expect(text.isDestructive)
    }

    @Test func clearingWebsiteDataSaysEveryTabSignsOut() {
        let text = CloseText.websiteData

        #expect(text.message == "Clear the website data of every browser tab?")
        #expect(text.details == "Browser tabs share their cookies, caches and stored data, so every site signs you out.")
        #expect(text.button == "Clear")
        #expect(text.isDestructive)
    }

    @Test func removingAnExtensionSaysItsDataGoesToo() {
        let text = CloseText.extensionRemoval("uBlock Origin")

        #expect(text.message == "Remove the extension “uBlock Origin”?")
        #expect(text.details == "Its settings and the data it stored go with it.")
        #expect(text.button == "Remove")
        #expect(text.isDestructive)
    }

    /// The conversation ends even when nothing runs, so a new session always asks.
    @Test func aNewOrchestratorSessionWithNothingRunningStillSaysTheConversationEnds() {
        let text = CloseText.orchestratorSession([])

        #expect(text.details == "The conversation ends. The workers keep running.")
        #expect(!text.isDestructive)
    }
}

@MainActor
struct CloseAlertTests {
    /// Layout takes Return from a destructive button, as a sheet does when it shows, and the close must still go with Return.
    @Test func returnConfirmsAndEscapeCancels() {
        let alert = CloseAlert.alert(for: CloseText.tab("server", .program("npm")))
        alert.layout()

        #expect(alert.buttons.map(\.title) == ["Close", "Cancel"])
        #expect(alert.buttons[0].keyEquivalent == "\r")
        #expect(alert.buttons[1].keyEquivalent == "\u{1B}")
    }

    /// A reflex Return never loses data, so it goes to Cancel.
    @Test func aDestructiveConfirmationGivesReturnToCancel() {
        let alert = CloseAlert.alert(for: .websiteData)
        alert.layout()

        #expect(alert.buttons.map(\.title) == ["Clear", "Cancel"])
        #expect(alert.buttons[0].hasDestructiveAction)
        #expect(alert.buttons[0].keyEquivalent.isEmpty)
        #expect(alert.buttons[1].keyEquivalent == "\r")
    }
}
