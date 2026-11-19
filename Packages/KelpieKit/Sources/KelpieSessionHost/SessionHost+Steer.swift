import Darwin
import Foundation
import KelpieCore
import KelpieSession

extension HostLoop {
    /// An agent may read a paste and its Return in one chunk as part of the paste, so the Return comes a moment later.
    static let submitDelay = 150
    /// Long enough for Claude Code to redraw its panel after a key, and few enough keys that a stuck panel gives up in about 2 s.
    static let panelKeyDelay = 250
    static let panelKeyLimit = 8

    /// Only a control client steers, and only the agent state it saw, so text never lands in a turn that started since.
    func steer(_ steer: AgentSteer) {
        guard let agent, let next = agent.after(steer, now: Date()) else { return }
        let flags = screen.kittyKeyboardFlags
        switch steer.action {
        case let .send(text), let .type(text):
            pendingMessage = text
            panelKeys = 0
            typeToMainAgent()
        case .interrupt:
            queueInput(AgentTyping.escape(kittyFlags: flags))
        case .stop:
            guard Self.controllingTerminal(of: agent.processID) == terminalDevice else { return }
            kill(agent.processID, SIGTERM)
        }
        setAgent(next)
    }

    /// A message always goes to the main agent, even after the user showed a subagent in the terminal.
    /// Each key waits for the redraw, and a panel that never shows the main agent drops the message rather than hand it to a subagent.
    func typeToMainAgent() {
        guard let text = pendingMessage else { return }
        let flags = screen.kittyKeyboardFlags
        if let key = AgentPanel.keyToShowMain(on: screen.text) {
            guard panelKeys < Self.panelKeyLimit else {
                pendingMessage = nil
                Log.sessions.error("dropped a message because the agent panel never showed the main agent")
                return
            }
            panelKeys += 1
            queueInput(AgentTyping.key(key, kittyFlags: flags))
            queue.startTimer(Self.panelTimer, milliseconds: Self.panelKeyDelay)
            return
        }
        pendingMessage = nil
        queueInput(AgentTyping.paste(text, bracketed: screen.isDECModeSet(2004)))
        pendingSubmit = AgentTyping.submit(kittyFlags: flags)
        queue.startTimer(Self.submitTimer, milliseconds: Self.submitDelay)
    }

    func submit() {
        guard let keys = pendingSubmit else { return }
        pendingSubmit = nil
        queueInput(keys)
    }
}
