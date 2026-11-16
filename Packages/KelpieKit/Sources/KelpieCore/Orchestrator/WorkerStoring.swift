/// Where the orchestrator role keeps the workers it owns, so they survive a quit and relaunch and a new conversation.
@MainActor
public protocol WorkerStoring: AnyObject {
    func load() -> [OwnedWorker]
    func save(_ workers: [OwnedWorker])
    /// The activity that belongs to no worker.
    func loadActivity() -> [ActivityEntry]
    func saveActivity(_ entries: [ActivityEntry])
}
