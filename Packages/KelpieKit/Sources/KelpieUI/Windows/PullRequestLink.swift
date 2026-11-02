import Foundation
import KelpieCore

enum PullRequestLink {
    /// A check or thread opens only from the activity Kelpie fetched, so the socket never opens a URL it was handed.
    static func url(
        of space: Space,
        item: PullRequestItem = .page,
        in workspace: Workspace,
        activities: PullRequestActivityRefresh = PullRequestActivityRefresh(),
        pullRequests: (ProjectID) -> [String: PullRequest],
    ) throws(CommandError) -> URL {
        guard let project = workspace.project(of: space), let branch = workspace.worktree(of: space)?.branch,
              let pullRequest = pullRequests(project)[branch], let url = pullRequest.webURL
        else { throw .invalidArguments("no pull request for this space") }
        let activity = activities.activities[pullRequest.id]
        switch item {
        case .page:
            return url
        case let .check(id):
            guard let check = activity?.checks.first(where: { $0.id == id }), let link = check.link(pullRequest: url) else {
                throw .invalidArguments("no such check on this pull request")
            }
            return link
        case let .thread(id):
            guard let thread = activity?.threads.first(where: { $0.id == id }) else { throw .invalidArguments("no such thread on this pull request") }
            guard let link = thread.link else { throw .invalidArguments("this thread has no GitHub link") }
            return link
        }
    }
}
