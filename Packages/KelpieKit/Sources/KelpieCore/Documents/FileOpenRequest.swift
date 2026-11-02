public struct FileOpenRequest: Equatable, Sendable {
    public let path: String
    public let pane: PaneID?

    public init(arguments: [String: String], home: String) throws(CommandError) {
        var rest = arguments
        let pane = try rest.takeID("pane").map(PaneID.init)
        try rest.rejectUnknown(allowing: "path")
        guard let path = rest["path"] else { throw .invalidArguments("path is required") }
        self.path = try File.canonical(path, home: home)
        self.pane = pane
    }
}
