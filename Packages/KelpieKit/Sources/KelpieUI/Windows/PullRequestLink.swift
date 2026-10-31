import Foundation
import KelpieCore

enum PullRequestLink {
    static func url(of space: Space, in workspace: Workspace, pullRequests: (ProjectID) -> [String: PullRequest]) throws(CommandError) -> URL {
        guard let project = workspace.project(of: space), let branch = workspace.worktree(of: space)?.branch,
              let url = pullRequests(project)[branch]?.webURL
        else { throw .invalidArguments("no pull request for this space") }
        return url
    }
}
