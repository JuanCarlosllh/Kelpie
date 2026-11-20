public extension SettingDescriptor {
    static let maxWorkers = SettingDescriptor(
        key: "orchestrator.max-workers", title: "Maximum workers", keywords: ["cap", "limit", "agents", "worker"], section: .orchestrator,
        group: "Workers", kind: .number(1 ... 20, step: 1, unit: "workers"),
        note: "Starting a worker past this number fails. Workers already running keep going.", fallback: .number(4),
    )
    static let workerPlacement = SettingDescriptor(
        key: "orchestrator.worker-placement", title: "Worker list", keywords: ["dashboard", "sidebar", "position", "side", "left", "right"],
        section: .orchestrator, group: "Workers", kind: .choice(WorkerPlacement.allCases.map { SettingChoice($0.rawValue, $0.title) }),
        note: "The side of the orchestrator's space where the column of its workers shows. A worker opens in the same column.",
        fallback: .string(WorkerPlacement.left.rawValue),
    )
    static let skipWorkerPermissions = SettingDescriptor(
        key: "orchestrator.skip-worker-permissions", title: "Skip worker permissions", keywords: ["yolo", "dangerously", "bypass", "prompts", "approval"],
        section: .orchestrator, group: "Workers", kind: .toggle,
        note: "Starts new workers with --dangerously-skip-permissions, so they run every tool without asking. Only you can turn this on.",
        fallback: .bool(false),
    )
    static let skipOrchestratorPermissions = SettingDescriptor(
        key: "orchestrator.skip-orchestrator-permissions", title: "Skip orchestrator permissions and sandbox",
        keywords: ["yolo", "dangerously", "bypass", "prompts", "approval", "sandbox"], section: .orchestrator, group: "Session", kind: .toggle,
        note: "Starts new orchestrator sessions with --dangerously-skip-permissions and no sandbox, so its shell reaches the network and the main socket.",
        fallback: .bool(false),
    )
}

public enum OrchestratorPermissions {
    public static func skipped(_ values: SettingValues) -> Bool {
        values.resolved(.skipOrchestratorPermissions) == .bool(true)
    }
}

public enum WorkerPermissions {
    public static func skipped(_ values: SettingValues) -> Bool {
        values.resolved(.skipWorkerPermissions) == .bool(true)
    }
}
