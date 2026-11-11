public extension SettingDescriptor {
    static let maxWorkers = SettingDescriptor(
        key: "orchestrator.max-workers", title: "Maximum workers", keywords: ["cap", "limit", "agents", "worker"], section: .orchestrator,
        group: "Workers", kind: .number(1 ... 20, step: 1, unit: "workers"),
        note: "Starting a worker past this number fails. Workers already running keep going.", fallback: .number(4),
    )
}
