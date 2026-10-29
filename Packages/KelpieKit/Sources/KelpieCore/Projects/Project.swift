public struct Project: Codable, Sendable, Equatable, Identifiable {
    public let id: ProjectID
    public let name: String
    public let folder: String

    public init(id: ProjectID, name: String, folder: String) {
        self.id = id
        self.name = name
        self.folder = folder
    }
}

public struct SavedWorkspace: Codable, Sendable, Equatable {
    public var lastProjectID: Int
    public var projects: [Project]
    public var selectedProject: ProjectID?

    public init(lastProjectID: Int = 0, projects: [Project] = [], selectedProject: ProjectID? = nil) {
        self.lastProjectID = lastProjectID
        self.projects = projects
        self.selectedProject = selectedProject
    }
}
