public extension SettingDescriptor {
    static let maxWorkers = SettingDescriptor(
        key: "orchestrator.max-workers", title: "Maximum workers", keywords: ["cap", "limit", "agents", "worker"], section: .orchestrator,
        group: "Workers", kind: .number(1 ... 20, step: 1, unit: "workers"),
        note: "Starting a worker past this number fails. Workers already running keep going.", fallback: .number(4),
    )
    static let workerPlacement = SettingDescriptor(
        key: "orchestrator.worker-placement", title: "Worker list", keywords: ["dashboard", "sidebar", "position", "side", "left", "right", "bottom"],
        section: .orchestrator, group: "Workers", kind: .choice(WorkerPlacement.allCases.map { SettingChoice($0.rawValue, $0.title) }),
        note: "Where the orchestrator shows its workers: below its terminals, or as a column beside them.", fallback: .string(WorkerPlacement.bottom.rawValue),
    )
}
