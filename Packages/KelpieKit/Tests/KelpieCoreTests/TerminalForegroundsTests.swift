import KelpieCore
import Testing

struct TerminalForegroundsTests {
    private let tab = TerminalID(rawValue: 4)

    private func running(_ name: String?) -> TerminalForegrounds {
        var foregrounds = TerminalForegrounds()
        foregrounds.apply(.foreground(name), to: tab)
        return foregrounds
    }

    @Test func aReportedProgramIsKeptUntilThePromptReturns() {
        var foregrounds = running("npm")
        #expect(foregrounds.names[tab] == "npm")

        foregrounds.apply(.foreground(nil), to: tab)

        #expect(foregrounds.names[tab] == nil)
    }

    /// A lost host runs nothing the app can see, so a close must not ask about it.
    @Test func aLostHostClearsTheProgram() {
        var foregrounds = running("npm")

        foregrounds.apply(.lost, to: tab)

        #expect(foregrounds.names.isEmpty)
    }

    @Test func anAgentReportLeavesTheProgram() {
        var foregrounds = running("claude")

        foregrounds.apply(.agent(nil), to: tab)

        #expect(foregrounds.names[tab] == "claude")
    }

    @Test func aForgottenTabKeepsNoProgram() {
        var foregrounds = running("npm")

        foregrounds.forget(tab)

        #expect(foregrounds.names.isEmpty)
    }
}
