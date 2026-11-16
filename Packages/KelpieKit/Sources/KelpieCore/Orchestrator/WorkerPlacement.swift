/// Where the orchestrator's space shows its workers: below the terminals, or as a column beside them.
public enum WorkerPlacement: String, CaseIterable, Sendable {
    case bottom
    case left
    case right

    public init(values: SettingValues = SettingValues()) {
        guard case let .string(text) = values.effective(SettingDescriptor.workerPlacement.key) else {
            self = .bottom
            return
        }
        self = Self(rawValue: text) ?? .bottom
    }

    public var isBeside: Bool {
        self != .bottom
    }

    public var title: String {
        switch self {
        case .bottom: "Bottom"
        case .left: "Left"
        case .right: "Right"
        }
    }
}

/// Receives the placement and the cap whenever a setting changes.
@MainActor
public protocol WorkerPlacementConfiguring: AnyObject {
    func apply(_ placement: WorkerPlacement)
    func apply(_ cap: WorkerCap)
}
