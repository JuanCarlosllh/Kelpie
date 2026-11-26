public struct Project: Codable, Sendable, Equatable, Identifiable {
    public let id: ProjectID
    public let name: String
    public let folder: String
    public var color: ProjectColor?

    public init(id: ProjectID, name: String, folder: String, color: ProjectColor? = nil) {
        self.id = id
        self.name = name
        self.folder = folder
        self.color = color
    }
}

public struct SavedWorkspace: Codable, Sendable, Equatable {
    public var lastProjectID: Int
    public var projects: [Project]
    public var selectedProject: ProjectID?
    public var selectedWorktree: String?
    /// Nil rather than false, so a file without the orchestrator selected reads as older builds wrote it.
    public var isOrchestratorSelected: Bool?
    /// Nil rather than empty, for the same reason.
    public var companions: [CompanionLink]?

    public init(
        lastProjectID: Int = 0,
        projects: [Project] = [],
        selectedProject: ProjectID? = nil,
        selectedWorktree: String? = nil,
        isOrchestratorSelected: Bool? = nil,
        companions: [CompanionLink]? = nil,
    ) {
        self.lastProjectID = lastProjectID
        self.projects = projects
        self.selectedProject = selectedProject
        self.selectedWorktree = selectedWorktree
        self.isOrchestratorSelected = isOrchestratorSelected
        self.companions = companions
    }
}
