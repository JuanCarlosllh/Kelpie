public enum ProjectStoreError: Error, Equatable, CustomStringConvertible {
    case readOnly
    case saveFailed

    public var description: String {
        switch self {
        case .readOnly: "the project list could not be read, so Kelpie will not overwrite it, see scripts/logs.sh"
        case .saveFailed: "the project list could not be saved, see scripts/logs.sh"
        }
    }
}

@MainActor
public protocol ProjectStoring: AnyObject {
    func load() -> SavedWorkspace
    func save(_ saved: SavedWorkspace) throws(ProjectStoreError)
}

public extension ProjectStoring {
    func commit(_ next: Workspace, to current: inout Workspace) throws(ProjectStoreError) {
        if next.saved != current.saved {
            try save(next.saved)
        }
        current = next
    }
}
