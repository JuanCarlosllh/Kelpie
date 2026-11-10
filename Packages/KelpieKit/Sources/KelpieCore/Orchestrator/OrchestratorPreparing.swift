public enum OrchestratorError: Error, Equatable, CustomStringConvertible {
    case folderNotWritable

    public var description: String {
        switch self {
        case .folderNotWritable: "the orchestrator's folder or its Claude Code settings could not be written, see scripts/logs.sh"
        }
    }
}

/// The orchestrator's own folder, outside every project.
@MainActor
public protocol OrchestratorPreparing: AnyObject {
    var folder: String { get }
    var socket: String { get }
    /// Writes the folder's Claude Code settings and returns the launch that starts a new orchestrator there.
    func prepare() throws(OrchestratorError) -> TerminalLaunch
}
