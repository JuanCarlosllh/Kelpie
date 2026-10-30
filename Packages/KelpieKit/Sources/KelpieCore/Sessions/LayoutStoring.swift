public enum LayoutStoreError: Error, Equatable, CustomStringConvertible {
    case readOnly
    case saveFailed

    public var description: String {
        switch self {
        case .readOnly: "the layout file is newer than this Kelpie, so it is not overwritten, see scripts/logs.sh"
        case .saveFailed: "the layout could not be saved, see scripts/logs.sh"
        }
    }
}

@MainActor
public protocol LayoutStoring: AnyObject {
    func load() -> SavedLayout?
    func save(_ layout: SavedLayout) throws(LayoutStoreError)
}
