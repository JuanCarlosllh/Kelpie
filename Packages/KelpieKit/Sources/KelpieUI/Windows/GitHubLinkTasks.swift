import KelpieCore

/// The pull requests and issues that conversations link to near the screen, read through `gh` in batches.
@MainActor
final class GitHubLinkTasks {
    private static let batch = 50

    private let finder: any PullRequestFinding
    private var state = GitHubItemRefresh()
    private var mentions: [ObjectIdentifier: Set<GitHubNumber>] = [:]
    private var isAsking = false
    private var asksAgain = false
    var onChange: (() -> Void)?

    init(finder: any PullRequestFinding) {
        self.finder = finder
    }

    var items: [GitHubNumber: GitHubItem] {
        state.items
    }

    /// True when the list shows an item never asked for, which is worth a refresh now.
    func mention(_ numbers: Set<GitHubNumber>, from list: ObjectIdentifier) -> Bool {
        mentions[list] = numbers.isEmpty ? nil : numbers
        return numbers.contains { !state.hasAsked($0) }
    }

    /// One request at a time. A refresh asked for meanwhile runs once the request ends, with the keys shown by then.
    func refresh() async {
        guard !isAsking else {
            asksAgain = true
            return
        }
        isAsking = true
        defer { isAsking = false }
        repeat {
            asksAgain = false
            let wanted = mentions.values.reduce(into: Set<GitHubNumber>()) { $0.formUnion($1) }
            state.keep(only: wanted)
            var due = state.due(wanted, now: .now)
            while !due.isEmpty, await ask(Array(due.prefix(Self.batch))) {
                due = state.due(wanted, now: .now)
            }
        } while asksAgain
    }

    /// Runs in a task of its own, since a cancelled request would read as a failure. False once it failed.
    private func ask(_ numbers: [GitHubNumber]) async -> Bool {
        let finder = finder
        let outcome = await Task { () -> Result<[GitHubNumber: GitHubItem], PullRequestError> in
            do throws(PullRequestError) { return try await .success(finder.items(numbers)) } catch { return .failure(error) }
        }.value
        defer { onChange?() }
        switch outcome {
        case let .success(found):
            state.apply(found, asked: numbers, at: .now)
            return true
        case let .failure(error):
            if state.fail(error, at: .now) { Log.git.error("linked pull requests and issues not read: \(error.description, privacy: .public)") }
            return false
        }
    }
}
