import Foundation
import KelpieCore
import Testing

/// A tab that runs Claude Code shows its conversation or its terminal, and the shell whenever Claude Code is gone.
struct TabModesTests {
    private let tab = TerminalID(rawValue: 7)
    private let other = TerminalID(rawValue: 8)

    private func claude(session: String = "s1") -> AgentStatus {
        AgentStatus(kind: .claude, state: .idle, since: Date(timeIntervalSince1970: 0), processID: 10, agentSession: session)
    }

    @Test func aTabShowsItsTerminalUntilTheUserChoosesItsConversation() {
        var modes = TabModes()
        #expect(modes.shows(tab, agent: claude()) == .terminal)

        modes.choose(.conversation, for: tab)

        #expect(modes.shows(tab, agent: claude()) == .conversation)
        #expect(modes.shows(other, agent: claude()) == .terminal)
    }

    @Test func theShellShowsWhileClaudeCodeIsGoneAndTheConversationComesBackWithIt() {
        var modes = TabModes()
        modes.choose(.conversation, for: tab)

        #expect(modes.shows(tab, agent: nil) == .terminal)
        #expect(modes.choice(of: tab) == .conversation)
        #expect(modes.shows(tab, agent: claude(session: "s2")) == .conversation)
    }

    @Test func anotherAgentOrAnAgentWithoutASessionHasNoConversation() {
        var modes = TabModes()
        modes.choose(.conversation, for: tab)
        let other = AgentStatus(kind: AgentKind(rawValue: "codex"), state: .idle, since: .now, processID: 10, agentSession: "s1")

        #expect(modes.shows(tab, agent: other) == .terminal)
        #expect(modes.shows(tab, agent: claude(session: "")) == .terminal)
    }

    @Test func choosingTheTerminalOrClosingTheTabForgetsTheConversation() {
        var modes = TabModes()
        modes.choose(.conversation, for: tab)
        modes.choose(.conversation, for: other)

        modes.choose(.terminal, for: tab)
        modes.forget(other)

        #expect(modes.choice(of: tab) == .terminal)
        #expect(modes.choice(of: other) == .terminal)
    }

    @Test func theChoicesComeBackFromTheSavedTerminals() throws {
        let session = try #require(SessionID(rawValue: "00000000000a"))
        var saved = SavedTerminal(id: tab, session: session, folder: "/f", title: "t", hasExited: false)
        saved.view = .conversation
        let plain = SavedTerminal(id: other, session: session, folder: "/f", title: "t", hasExited: false)

        let modes = TabModes(saved: [saved, plain])

        #expect(modes.choice(of: tab) == .conversation)
        #expect(modes.choice(of: other) == .terminal)
    }

    @Test func aSavedTerminalKeepsItsViewAndAnOlderFileReadsAsTerminal() throws {
        let session = try #require(SessionID(rawValue: "00000000000a"))
        var saved = SavedTerminal(id: tab, session: session, folder: "/f", title: "t", hasExited: false)
        saved.view = .conversation

        let copy = try JSONDecoder().decode(SavedTerminal.self, from: JSONEncoder().encode(saved))
        let older = #"{"id":7,"session":"00000000000a","folder":"/f","title":"t","hasExited":false}"#
        let plain = try JSONEncoder().encode(SavedTerminal(id: tab, session: session, folder: "/f", title: "t", hasExited: false))

        #expect(copy.view == .conversation)
        #expect(try JSONDecoder().decode(SavedTerminal.self, from: Data(older.utf8)).view == nil)
        #expect(String(bytes: plain, encoding: .utf8)?.contains("view") == false)
    }
}
