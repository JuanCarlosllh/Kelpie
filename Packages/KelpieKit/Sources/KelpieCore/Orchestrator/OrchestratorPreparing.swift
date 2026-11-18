import Foundation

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
    /// What every terminal of the orchestrator's space gets, on start and on restore.
    var access: OrchestratorAccess { get }
    /// Writes the folder's Claude Code settings and returns the launch that starts a new orchestrator there.
    func prepare() throws(OrchestratorError) -> TerminalLaunch
    /// The worker's agent in its worktree, with no Kelpie socket.
    func workerLaunch(_ agent: WorkerAgent, in folder: String) -> TerminalLaunch
    /// Creates the workflows folder and the plugin that loads it into the orchestrator, and returns the folder.
    func prepareWorkflows() throws(OrchestratorError) -> String
    func workflows() throws(OrchestratorError) -> [Workflow]
    /// Saves an image the user attached inside the folder, where Claude Code reads it with no prompt, and returns its path.
    func saveImage(_ data: Data, fileExtension: String) throws(OrchestratorError) -> String
}
