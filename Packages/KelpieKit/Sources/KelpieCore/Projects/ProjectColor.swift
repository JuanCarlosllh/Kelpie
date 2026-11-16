/// The colours of the macOS system palette that a user can give a project. Each adapts to light and dark.
public enum ProjectColor: String, CaseIterable, Codable, Sendable {
    case red, orange, yellow, green, teal, blue, indigo, purple, pink

    public var title: String {
        rawValue.prefix(1).uppercased() + rawValue.dropFirst()
    }
}

public struct ProjectColorRequest: Equatable, Sendable {
    public static let noColor = "none"

    public let project: ProjectID?
    public let color: ProjectColor?

    public init(project: ProjectID?, color: ProjectColor?) {
        self.project = project
        self.color = color
    }

    public init(arguments: [String: String]) throws(CommandError) {
        try arguments.rejectUnknown(allowing: "project", "color")
        var rest = arguments
        let project = try rest.takeID("project").map(ProjectID.init)
        guard let value = rest["color"] else { throw .invalidArguments("color is required") }
        guard value == Self.noColor || ProjectColor(rawValue: value) != nil else {
            let names = [Self.noColor] + ProjectColor.allCases.map(\.rawValue)
            throw .invalidArguments("color must be one of \(names.joined(separator: ", "))")
        }
        self.init(project: project, color: ProjectColor(rawValue: value))
    }
}

public extension Workspace {
    mutating func setColor(_ color: ProjectColor?, of id: ProjectID?) throws(CommandError) {
        let target = try targetProject(id).id
        guard let index = saved.projects.firstIndex(where: { $0.id == target }) else { return }
        saved.projects[index].color = color
    }
}
