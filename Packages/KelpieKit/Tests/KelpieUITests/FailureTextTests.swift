import KelpieCore
@testable import KelpieUI
import Testing

struct FailureTextTests {
    /// A fading tab, a queued click or an alert can outlive its tab, and the tab is then already closed.
    @Test(arguments: [CommandDescriptor.closeTerminal, .closeOtherTerminals, .selectTerminal])
    func aTabThatWentAwayFirstNeedsNoAlert(descriptor: CommandDescriptor) {
        #expect(FailureText.of(TerminalError.unknown(TerminalID(rawValue: 69)), from: descriptor) == nil)
    }

    @Test func noFocusedTabStillSaysThereIsNone() {
        let text = FailureText.of(TerminalError.noTerminal, from: .closeOtherTerminals)

        #expect(text == FailureText(message: "Close Other Tabs failed", details: "No terminal is selected."))
    }

    @Test func aProgramThatStartedAfterTheCheckStillSaysWhyTheTabStayed() {
        let text = FailureText.of(TerminalError.running("npm in “server”"), from: .closeTerminal)

        #expect(text == FailureText(message: "Close Tab failed", details: "Still running: npm in “server”, pass force=true to stop anyway."))
    }

    @Test func invalidArgumentsShowTheirReasonUnderTheTitleWithoutItsEllipsis() {
        let text = FailureText.of(CommandError.invalidArguments("no pane 3"), from: .deleteWorktree)

        #expect(text == FailureText(message: "Delete Worktree failed", details: "No pane 3."))
    }
}
