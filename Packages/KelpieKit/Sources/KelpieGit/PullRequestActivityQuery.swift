/// Arguments for the inspector's question about one pull request, by its GraphQL node ID.
enum PullRequestActivityQuery {
    private static let contexts = "contexts(first: 100) { totalCount nodes { __typename "
        + "... on CheckRun { id name status conclusion isRequired(pullRequestId: $id) detailsUrl url startedAt completedAt title "
        + "checkSuite { app { name } workflowRun { workflow { name } } } } "
        + "... on StatusContext { id context state isRequired(pullRequestId: $id) targetUrl description createdAt } } }"
    private static let reviewers = "requestedReviewer { __typename ... on User { login } ... on Team { slug } "
        + "... on Bot { login } ... on Mannequin { login } ... on EnterpriseTeam { slug } }"
    private static let threads = "reviewThreads(first: 100) { totalCount nodes { id isResolved isOutdated path line originalLine "
        + "subjectType comments(first: 1) { nodes { author { __typename login } bodyText url } } } }"
    private static let author = "author { __typename login avatarUrl(size: 48) }"
    private static let comments = "comments(last: 50) { totalCount nodes { id \(author) body createdAt url isMinimized } } "
        + "reviews(last: 50) { nodes { id \(author) body state submittedAt url isMinimized } }"

    static let document = "query($id: ID!) { node(id: $id) { ... on PullRequest { id repository { nameWithOwner } "
        + "commits(last: 1) { nodes { commit { oid statusCheckRollup { \(contexts) } } } } "
        + "latestOpinionatedReviews(first: 20) { nodes { author { login } state } } "
        + "reviewRequests(first: 20) { nodes { \(reviewers) } } \(threads) \(comments) } } }"

    static func arguments(id: String) -> [String] {
        ["api", "graphql", "-f", "query=\(document)", "-f", "id=\(id)"]
    }
}
