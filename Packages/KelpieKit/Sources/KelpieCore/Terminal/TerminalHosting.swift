@MainActor
public protocol TerminalHosting: AnyObject {
    func open(_ launch: TerminalLaunch) async throws(TerminalError) -> TerminalID
    func close(_ id: TerminalID?, force: Bool) throws(TerminalError)
    func text(of id: TerminalID?) throws(TerminalError) -> String
}
