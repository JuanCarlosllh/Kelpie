import Foundation
import KelpieCore

extension MainWindow {
    func projectListings() async throws -> [ProjectListing] {
        guard let repositories = orchestration?.repositories else { throw WorkerError.noOrchestrator }
        var listings: [ProjectListing] = []
        for project in workspace.projects {
            await listings.append(ProjectListing(name: project.name, folder: project.folder, remote: repositories.remote(of: project.folder)))
        }
        return listings
    }

    func requestClone(_ request: CloneRequest) throws {
        guard let orchestration else { throw WorkerError.noOrchestrator }
        orchestration.askClone(request)
        Log.orchestrator.info("the orchestrator asks the user to clone a repository")
    }

    /// Only the dashboard and the main socket reach this. A failure keeps the request, so the user can fix the cause and clone again.
    func cloneProject(_ url: String, into folder: String?) async throws -> ProjectListing {
        guard let orchestration else { throw WorkerError.noOrchestrator }
        guard let name = CloneRequest.folderName(of: url) else { throw CloneError.invalidURL }
        guard let folder else { throw CloneError.noProjectsFolder }
        let path = (folder as NSString).appendingPathComponent(name)
        if FileManager.default.fileExists(atPath: path) {
            guard let remote = await orchestration.repositories.remote(of: path), CloneRequest.sameRepository(remote, url) else {
                throw CloneError.folderExists(path)
            }
        } else {
            try await orchestration.repositories.clone(url, to: path)
        }
        try await addProject(folder: path)
        let project = workspace.projects.first { $0.folder == path }
        let listing = ProjectListing(name: project?.name ?? name, folder: path, remote: url)
        orchestration.settleClone(url, details: ["decision": "granted", "project": listing.name])
        Log.orchestrator.info("cloned a repository as a project")
        return listing
    }

    func refuseClone(_ url: String) throws {
        guard let orchestration, orchestration.cloneRequest(for: url) != nil else {
            throw CommandError.invalidArguments("no clone of \(url) waits for the user")
        }
        orchestration.settleClone(url, details: ["decision": "refused"])
        Log.orchestrator.info("the user refused to clone a repository")
    }
}

extension WorkspaceModel {
    func cloneProject(_ url: String) async throws {
        _ = try await window?.registry.run(CommandDescriptor.cloneProject.id, arguments: ["url": url])
    }

    func refuseClone(_ url: String) {
        run(.refuseClone, ["url": url])
    }
}
