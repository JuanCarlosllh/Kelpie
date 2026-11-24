/// Arguments for `gh api graphql`. Every value rides as a `-f` variable: `-F` would read `@file` and turn `123` into a number.
enum PullRequestQuery {
    static let botLogin = "octo-reviewer"

    private static let node = "id number title url state isDraft updatedAt mergeable mergeStateStatus "
        + "baseRefName additions deletions reviewDecision author { login } repository { nameWithOwner } "
        + "commits(last: 1) { nodes { commit { statusCheckRollup { state contexts(first: 0) "
        + "{ checkRunCountsByState { state count } statusContextCountsByState { state count } } } } } }"
    private static let threads = "query($ids: [ID!]!) { nodes(ids: $ids) { ... on PullRequest { id reviewThreads(first: 100) "
        + "{ nodes { isResolved comments(first: 1) { nodes { author { login } } } } } } } }"

    static func arguments(repository: GitHubRepository, branches: [String], headPrefixes: [String] = []) -> [String] {
        let aliases = branches.indices.map { "b\($0)" }
        let searches = headPrefixes.indices.map { "s\($0)" }
        let declarations = (["$owner: String!", "$name: String!"] + (aliases + searches).map { "$\($0): String!" }).joined(separator: ", ")
        let fields = aliases.map { alias in
            "\(alias): pullRequests(headRefName: $\(alias), first: 3, states: [OPEN, CLOSED, MERGED], "
                + "orderBy: {field: UPDATED_AT, direction: DESC}) { nodes { \(node) } }"
        }
        let found = searches.map { alias in
            "\(alias): search(query: $\(alias), type: ISSUE, first: 50) { nodes { ... on PullRequest { headRefName \(node) } } }"
        }
        let document = "query(\(declarations)) { repository(owner: $owner, name: $name) { \(fields.joined(separator: " ")) } "
            + "\(found.joined(separator: " "))}"
        let queries = headPrefixes.map { "repo:\(repository.owner)/\(repository.name) is:pr head:\($0) sort:created-desc" }
        return ["api", "graphql", "-f", "query=\(document)", "-f", "owner=\(repository.owner)", "-f", "name=\(repository.name)"]
            + zip(aliases + searches, branches + queries).flatMap { ["-f", "\($0)=\($1)"] }
    }

    static func threadArguments(ids: [String]) -> [String] {
        ["api", "graphql", "-f", "query=\(threads)"] + ids.flatMap { ["-f", "ids[]=\($0)"] }
    }
}
