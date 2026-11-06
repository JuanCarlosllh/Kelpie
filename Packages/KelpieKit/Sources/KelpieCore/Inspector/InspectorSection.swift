public enum InspectorSection: String, CaseIterable, Codable, Sendable {
    case files, sourceControl, pullRequest, issue

    public var title: String {
        switch self {
        case .files: "Files"
        case .sourceControl: "Source Control"
        case .pullRequest: "Pull Request"
        case .issue: "Issue"
        }
    }

    public var symbol: String {
        switch self {
        case .files: "folder"
        case .sourceControl: "arrow.triangle.branch"
        case .pullRequest: "arrow.triangle.pull"
        case .issue: "ticket"
        }
    }

    public static func target(in arguments: [String: String]) throws(CommandError) -> InspectorSection {
        try arguments.rejectUnknown(allowing: "section")
        guard let value = arguments["section"] else { throw .invalidArguments("section is required") }
        guard let section = InspectorSection(rawValue: value) else {
            throw .invalidArguments("section must be one of \(allCases.map(\.rawValue).joined(separator: ", "))")
        }
        return section
    }
}
