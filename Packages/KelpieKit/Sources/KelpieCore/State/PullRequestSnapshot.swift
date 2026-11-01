import Foundation

public struct PullRequestSnapshot: Codable, Sendable, Equatable {
    public let number: Int
    public let title: String
    public let url: URL
    public let status: PullRequestStatus
    public let repository: String
    public let baseBranch: String
    public let author: String?
    public let reviewDecision: ReviewDecision?
    public let additions: Int
    public let deletions: Int
    public let checks: CheckCounts?

    public init(_ pullRequest: PullRequest) {
        number = pullRequest.number
        title = pullRequest.title
        url = pullRequest.url
        status = pullRequest.status
        repository = pullRequest.details.repository
        baseBranch = pullRequest.details.baseBranch
        author = pullRequest.details.author
        reviewDecision = pullRequest.details.reviewDecision
        additions = pullRequest.details.additions
        deletions = pullRequest.details.deletions
        checks = pullRequest.details.checkCounts
    }
}
