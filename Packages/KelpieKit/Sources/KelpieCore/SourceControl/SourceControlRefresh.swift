/// Per space, the last good read and the last error, so a failed refresh keeps the lists on screen.
public struct SourceControlRefresh: Sendable {
    public private(set) var changes: [Space: SpaceChanges] = [:]
    public private(set) var errors: [Space: ChangeError] = [:]

    public init() {}

    public mutating func apply(_ read: SpaceChanges, to space: Space) {
        changes[space] = read
        errors[space] = nil
    }

    /// Returns true when the error is new, so it is logged once. A folder without history drops its lists, which no longer describe it.
    public mutating func fail(_ error: ChangeError, of space: Space) -> Bool {
        if error == .notRepository || error == .noCommits { changes[space] = nil }
        defer { errors[space] = error }
        return errors[space] != error
    }
}

/// The files a list shows, and how many it leaves out.
public struct ChangeList: Codable, Equatable, Sendable {
    public static let limit = 500

    public let files: [FileChange]
    public let more: Int

    public init(_ all: [FileChange]) {
        files = Array(all.prefix(Self.limit))
        more = max(0, all.count - Self.limit)
    }
}

public enum SourceControlAbsence: Equatable, Sendable {
    case scratchpad
    case orchestrator
    case looking
    case notRepository
    case noCommits
    case unavailable(ChangeError)

    public var reason: String {
        switch self {
        case .scratchpad: "scratchpad"
        case .orchestrator: "orchestrator"
        case .looking: "looking"
        case .notRepository: "notRepository"
        case .noCommits: "noCommits"
        case .unavailable: "unavailable"
        }
    }

    public var message: String {
        switch self {
        case .scratchpad: "The Scratchpad has no repository."
        case .orchestrator: "The Orchestrator has no repository."
        case .looking: "Reading the changes…"
        case .notRepository: "This folder is not in a git repository."
        case .noCommits: "The repository has no commits yet."
        case let .unavailable(error): "The changes could not be read: \(error)."
        }
    }
}
