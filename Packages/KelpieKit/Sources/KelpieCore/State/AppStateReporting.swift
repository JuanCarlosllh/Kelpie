@MainActor
public protocol AppStateReporting: AnyObject {
    func snapshot() -> AppSnapshot
}
