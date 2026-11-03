public struct FilesFilterRequest: Equatable, Sendable {
    public let query: String

    public init(arguments: [String: String]) throws(CommandError) {
        try arguments.rejectUnknown(allowing: "query")
        query = arguments["query"] ?? ""
    }
}

/// Only an editor from the table, so the socket can never launch an arbitrary app on the folder.
public struct FilesOpenWithRequest: Equatable, Sendable {
    public let editor: ExternalEditor

    public init(arguments: [String: String]) throws(CommandError) {
        try arguments.rejectUnknown(allowing: "app")
        guard let app = arguments["app"] else { throw .invalidArguments("app is required") }
        guard let editor = ExternalEditors.editor(id: app) else {
            throw .invalidArguments("\(app) is not an editor Kelpie knows; use a bundle ID such as dev.zed.Zed")
        }
        self.editor = editor
    }
}
