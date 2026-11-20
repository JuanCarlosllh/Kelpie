/// The side of the orchestrator's space where its worker column shows.
public enum WorkerPlacement: String, CaseIterable, Sendable {
    case left
    case right

    public init(values: SettingValues = SettingValues()) {
        guard case let .string(text) = values.effective(SettingDescriptor.workerPlacement.key) else {
            self = .left
            return
        }
        self = Self(rawValue: text) ?? .left
    }

    public var title: String {
        switch self {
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
