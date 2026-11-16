import Darwin
import Foundation
import KelpieCore
import KelpieSession

extension HostLoop {
    /// An agent may read a paste and its Return in one chunk as part of the paste, so the Return comes a moment later.
    static let submitDelay = 150

    /// Only a control client steers, and only the agent state it saw, so text never lands in a turn that started since.
    func steer(_ steer: AgentSteer) {
        guard let agent, let next = agent.after(steer, now: Date()) else { return }
        let flags = screen.kittyKeyboardFlags
        switch steer.action {
        case let .send(text), let .type(text):
            queueInput(AgentTyping.paste(text, bracketed: screen.isDECModeSet(2004)))
            pendingSubmit = AgentTyping.submit(kittyFlags: flags)
            queue.startTimer(Self.submitTimer, milliseconds: Self.submitDelay)
        case .interrupt:
            queueInput(AgentTyping.escape(kittyFlags: flags))
        case .stop:
            guard Self.controllingTerminal(of: agent.processID) == terminalDevice else { return }
            kill(agent.processID, SIGTERM)
        }
        setAgent(next)
    }

    func submit() {
        guard let keys = pendingSubmit else { return }
        pendingSubmit = nil
        queueInput(keys)
    }
}
