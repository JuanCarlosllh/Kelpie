public enum SessionUpdate: Equatable, Sendable {
    /// What the host says: its agent, or none.
    case agent(AgentStatus?)
    /// The program in front of the shell, or none at a prompt.
    case foreground(String?)
    /// The host went away, so its agent can still be resumed.
    case lost
}
