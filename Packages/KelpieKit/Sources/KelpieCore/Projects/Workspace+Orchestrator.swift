/// The orchestrator's space shows only the orchestrator's terminal. Anything else opened there lands in the Scratchpad.
public extension Workspace {
    static let orchestratorOnly = CommandError.invalidArguments("the Orchestrator's space holds only the orchestrator's terminal")

    func startFolder(of space: Space, home: String) -> String {
        switch space {
        case .orchestrator: orchestratorFolder ?? home
        case .scratchpad: home
        case let .project(id): project(id)?.folder ?? home
        case let .worktree(path): path
        }
    }

    /// Where a tab opened in `space` goes.
    func host(_ space: Space) -> Space {
        space == .orchestrator ? .scratchpad : space
    }

    mutating func attachOrchestrator(_ terminal: TerminalID) {
        try? edit(.orchestrator) { layout, newPane throws(CommandError) in try layout.open(terminal, newPane: newPane) }
    }

    /// A layout saved before this rule may hold shells beside the orchestrator. They move to the Scratchpad and keep running.
    mutating func keepOnlyOrchestrator(_ kept: TerminalID) {
        for terminal in terminals(in: .orchestrator) where terminal != kept {
            edit(.orchestrator) { layout, _ in layout.remove(terminal) }
            attach(terminal, to: .scratchpad)
        }
    }

    /// A new tab split into the orchestrator's space opens in the Scratchpad, and an existing one cannot move there.
    internal mutating func landOutsideOrchestrator(_ terminal: TerminalID) throws(CommandError) {
        guard space(of: terminal) == nil else { throw Self.orchestratorOnly }
        attach(terminal, to: .scratchpad)
    }
}
