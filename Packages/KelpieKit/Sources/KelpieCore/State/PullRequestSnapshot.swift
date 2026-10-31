import Foundation

public struct PullRequestSnapshot: Codable, Sendable, Equatable {
    public let number: Int
    public let title: String
    public let url: URL
    public let status: PullRequestStatus

    public init(_ pullRequest: PullRequest) {
        number = pullRequest.number
        title = pullRequest.title
        url = pullRequest.url
        status = pullRequest.status
    }
}
