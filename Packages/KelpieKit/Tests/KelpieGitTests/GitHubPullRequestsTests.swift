import Foundation
import KelpieCore
import KelpieGit
import Testing

struct GitHubPullRequestsTests {
    private static let withoutGh = "/usr/bin:/bin"
    private static let isolated = ["GIT_CONFIG_GLOBAL": "/dev/null", "GIT_CONFIG_NOSYSTEM": "1"]
    private static let ghInstalled = (ProcessInfo.processInfo.environment["PATH"] ?? "").split(separator: ":").contains {
        FileManager.default.isExecutableFile(atPath: "\($0)/gh")
    }

    private static let isLive = ProcessInfo.processInfo.environment["KELPIE_LIVE_GITHUB"] == "1"

    private let folder: String

    init() throws {
        let temporary = try FileManager.default.url(
            for: .itemReplacementDirectory, in: .userDomainMask, appropriateFor: URL(fileURLWithPath: NSTemporaryDirectory()), create: true,
        )
        folder = try #require(Folder.realPath(temporary.path))
    }

    private static func adapter(_ overrides: [String: String?] = [:]) -> GitHubPullRequests {
        var environment = ProcessInfo.processInfo.environment.merging(isolated) { _, new in new }
        for (name, value) in overrides {
            environment[name] = value
        }
        return GitHubPullRequests { [environment] in environment }
    }

    private func repository(origin: String?) throws -> String {
        let repo = "\(folder)/app"
        try FileManager.default.createDirectory(atPath: repo, withIntermediateDirectories: true)
        try git("init", "-q", "-b", "main", in: repo)
        if let origin { try git("remote", "add", "origin", origin, in: repo) }
        return repo
    }

    private func git(_ arguments: String..., in directory: String) throws {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/env")
        process.arguments = ["git", "-C", directory] + arguments
        process.environment = ProcessInfo.processInfo.environment.merging(Self.isolated) { _, new in new }
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        try process.run()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else { throw GitFixtureFailure(status: process.terminationStatus) }
    }

    /// Without gh on the path, a call to it would throw, so an empty answer proves it never ran.
    @Test(arguments: ["git@gitlab.com:acme/widget.git", nil])
    func aRepositoryOutsideGitHubIsNeverAskedAbout(origin: String?) async throws {
        let repo = try repository(origin: origin)

        let found = try await Self.adapter(["PATH": Self.withoutGh]).pullRequests(for: ["main"], in: repo)

        #expect(found.isEmpty)
    }

    @Test func noBranchesAskNothing() async throws {
        let found = try await Self.adapter(["PATH": Self.withoutGh]).pullRequests(for: [], in: "\(folder)/missing")

        #expect(found.isEmpty)
        #expect(try await Self.adapter(["PATH": Self.withoutGh]).threads(of: []).isEmpty)
    }

    @Test func aGitHubRepositoryWithoutGhSaysGhIsMissing() async throws {
        let repo = try repository(origin: "git@github.com:acme/widget.git")

        await #expect(throws: PullRequestError.ghMissing) {
            try await Self.adapter(["PATH": Self.withoutGh]).pullRequests(for: ["main"], in: repo)
        }
    }

    @Test(.enabled(if: ghInstalled))
    func aSignedOutGhSaysSo() async throws {
        let repo = try repository(origin: "https://github.com/acme/widget.git")
        let signedOut = Self.adapter(["GH_CONFIG_DIR": "\(folder)/gh", "GH_TOKEN": nil, "GITHUB_TOKEN": nil, "GH_ENTERPRISE_TOKEN": nil])

        await #expect(throws: PullRequestError.notAuthenticated) { try await signedOut.pullRequests(for: ["main"], in: repo) }
    }

    private func fakeGh(printing output: String, exiting status: Int32) throws -> GitHubPullRequests {
        let bin = "\(folder)/bin"
        try FileManager.default.createDirectory(atPath: bin, withIntermediateDirectories: true)
        try output.write(toFile: "\(folder)/reply.json", atomically: true, encoding: .utf8)
        try "#!/bin/sh\ncat '\(folder)/reply.json'\nexit \(status)\n".write(toFile: "\(bin)/gh", atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: "\(bin)/gh")
        return Self.adapter(["PATH": "\(bin):\(Self.withoutGh)"])
    }

    /// gh exits 1 when GitHub reports an error beside its data, such as a team the viewer cannot see.
    @Test func aPartialReplyStillGivesTheActivity() async throws {
        let activity = try await fakeGh(printing: ActivityFixture.partial, exiting: 1).activity(of: "PR_50")

        #expect(activity.id == "PR_50")
    }

    @Test func aFailedGhWithoutDataFails() async throws {
        await #expect(throws: PullRequestError.failed) {
            try await fakeGh(printing: #"{"errors":[{"message":"Something went wrong"}]}"#, exiting: 1).activity(of: "PR_50")
        }
    }

    @Test func aSignedOutGhStaysSignedOutForTheActivity() async throws {
        await #expect(throws: PullRequestError.notAuthenticated) {
            try await fakeGh(printing: "", exiting: 4).activity(of: "PR_50")
        }
    }

    /// Answers GraphQL with the activity, `api emojis` with the emoji table, and REST with the status history.
    /// It logs the path of each history ask and each emoji ask.
    private func scriptedGh(
        activity: String,
        history: String,
        historyStatus: Int32 = 0,
        emoji: String = "{}",
        emojiStatus: Int32 = 0,
    ) throws -> GitHubPullRequests {
        let bin = "\(folder)/bin"
        try FileManager.default.createDirectory(atPath: bin, withIntermediateDirectories: true)
        try activity.write(toFile: "\(folder)/activity.json", atomically: true, encoding: .utf8)
        try history.write(toFile: "\(folder)/history.json", atomically: true, encoding: .utf8)
        try emoji.write(toFile: "\(folder)/emoji.json", atomically: true, encoding: .utf8)
        let script = """
        #!/bin/sh
        if [ "$2" = graphql ]; then cat '\(folder)/activity.json'; exit 0; fi
        if [ "$2" = emojis ]; then echo emojis >> '\(folder)/emoji.log'; cat '\(folder)/emoji.json'; exit \(emojiStatus); fi
        echo "$4" >> '\(folder)/asks.log'
        cat '\(folder)/history.json'
        exit \(historyStatus)
        """
        try script.write(toFile: "\(bin)/gh", atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: "\(bin)/gh")
        return Self.adapter(["PATH": "\(bin):\(Self.withoutGh)"])
    }

    private var historyAsks: [String] {
        let log = (try? String(contentsOfFile: "\(folder)/asks.log", encoding: .utf8)) ?? ""
        return log.split(separator: "\n").map(String.init)
    }

    private var emojiAsks: Int {
        ((try? String(contentsOfFile: "\(folder)/emoji.log", encoding: .utf8)) ?? "").split(separator: "\n").count
    }

    private static let emojiTable = #"{"rocket":"https://github.githubassets.com/images/icons/emoji/unicode/1f680.png?v8","#
        + #""wave":"https://github.githubassets.com/images/icons/emoji/unicode/1f44b.png?v8"}"#

    private static let failedAt = "2026-10-30T12:59:19Z"

    private static func history(failingAt end: String, startedAt start: String) -> String {
        #"[{"id":2,"state":"failure","context":"ci/circleci: build","created_at":"\#(end)"},"#
            + #"{"id":1,"state":"pending","context":"ci/circleci: build","created_at":"\#(start)"}]"#
    }

    /// A finished status never changes, so its history is asked once while it keeps its end.
    @Test func aFinishedStatusIsTimedFromItsHistoryOnce() async throws {
        let adapter = try scriptedGh(activity: ActivityFixture.recorded, history: Self.history(failingAt: Self.failedAt, startedAt: "2026-10-30T12:54:10Z"))

        let first = try await adapter.activity(of: "PR_50")
        let second = try await adapter.activity(of: "PR_50")

        #expect(try first.checks[2].startedAt == Date("2026-10-30T12:54:10Z", strategy: .iso8601))
        #expect(second == first)
        #expect(historyAsks == ["repos/acme/app/commits/0a1b2c3d/statuses"])
    }

    /// A rerun gives the status a new end, so the run known for the old one no longer fits.
    @Test func aStatusThatEndsAgainIsAskedAgain() async throws {
        let adapter = try scriptedGh(activity: ActivityFixture.recorded, history: Self.history(failingAt: Self.failedAt, startedAt: "2026-10-30T12:54:10Z"))
        _ = try await adapter.activity(of: "PR_50")
        let rerun = "2026-10-30T13:20:00Z"
        try ActivityFixture.recorded.replacingOccurrences(of: Self.failedAt, with: rerun)
            .write(toFile: "\(folder)/activity.json", atomically: true, encoding: .utf8)
        try Self.history(failingAt: rerun, startedAt: "2026-10-30T13:15:00Z").write(toFile: "\(folder)/history.json", atomically: true, encoding: .utf8)

        let activity = try await adapter.activity(of: "PR_50")

        #expect(try activity.checks[2].startedAt == Date("2026-10-30T13:15:00Z", strategy: .iso8601))
        #expect(historyAsks.count == 2)
    }

    /// The times are extra: without them the section still shows every check.
    @Test func aFailedHistoryStillGivesTheActivity() async throws {
        let adapter = try scriptedGh(activity: ActivityFixture.recorded, history: "", historyStatus: 1)

        let activity = try await adapter.activity(of: "PR_50")

        #expect(activity.checks.count == 5)
        #expect(activity.checks[2].startedAt == nil)
    }

    /// Timing the statuses rebuilds the activity, and the conversation must come through it.
    @Test func aTimedActivityKeepsItsComments() async throws {
        let adapter = try scriptedGh(activity: ActivityFixture.recorded, history: Self.history(failingAt: Self.failedAt, startedAt: "2026-10-30T12:54:10Z"))

        let activity = try await adapter.activity(of: "PR_50")

        #expect(activity.checks[2].startedAt != nil)
        #expect(activity.comments.map(\.id) == ["IC_1", "IC_2", "IC_3", "PRR_1", "PRR_2", "PRR_4", "PRR_6"])
    }

    /// The table is read once per launch, and the activity keeps only the names its comments use.
    @Test func emojiShortcodesAreLookedUpOnce() async throws {
        let adapter = try scriptedGh(activity: ActivityFixture.recorded, history: "[]", emoji: Self.emojiTable)

        let first = try await adapter.activity(of: "PR_50")
        let second = try await adapter.activity(of: "PR_50")

        #expect(first.emoji == ["rocket": "🚀"])
        #expect(second.emoji == first.emoji)
        #expect(emojiAsks == 1)
    }

    /// Without the table the shortcodes stay as typed, and the next activity tries again.
    @Test func aFailedEmojiTableIsAskedAgain() async throws {
        let adapter = try scriptedGh(activity: ActivityFixture.recorded, history: "[]", emoji: "", emojiStatus: 1)

        let activity = try await adapter.activity(of: "PR_50")
        _ = try await adapter.activity(of: "PR_50")

        #expect(activity.emoji.isEmpty)
        #expect(activity.comments.count == 7)
        #expect(emojiAsks == 2)
    }

    @Test func commentsWithoutShortcodesAskForNoTable() async throws {
        let plain = ActivityFixture.recorded.replacingOccurrences(of: ":rocket:", with: "now")
        let adapter = try scriptedGh(activity: plain, history: "[]", emoji: Self.emojiTable)

        _ = try await adapter.activity(of: "PR_50")

        #expect(emojiAsks == 0)
    }

    /// A running status already starts at its pending post, and check runs carry both times.
    @Test func noFinishedStatusAsksNoHistory() async throws {
        let running = ActivityFixture.recorded.replacingOccurrences(of: #""state":"FAILURE""#, with: #""state":"PENDING""#)
        let adapter = try scriptedGh(activity: running, history: "[]")

        _ = try await adapter.activity(of: "PR_50")

        #expect(historyAsks.isEmpty)
    }

    @Test(.enabled(if: isLive && ghInstalled))
    func aLivePullRequestReadsItsActivity() async throws {
        let activity = try await Self.adapter().activity(of: "PR_kwDOAAAAAA8AAAABAAAAAA")

        #expect(activity.id == "PR_kwDOAAAAAA8AAAABAAAAAA")
    }

    @Test(.enabled(if: isLive && ghInstalled))
    func aLiveLinkReadsItsMergedPullRequestAndLeavesOutARepositoryThatIsNotThere() async throws {
        let merged = GitHubNumber(owner: "acme", repository: "status-tray", number: 1)
        let missing = GitHubNumber(owner: "acme", repository: "kelpie-no-such-repository", number: 1)

        let items = try await Self.adapter().items([merged, missing])

        #expect(items[merged]?.kind == .pullRequest)
        #expect(items[merged]?.state == .merged)
        #expect(items[missing] == nil)
    }

    @Test(.enabled(if: isLive && ghInstalled))
    func aLiveBranchReadsItsMergedPullRequest() async throws {
        let repo = try repository(origin: "https://github.com/acme/status-tray.git")
        let adapter = Self.adapter()

        let found = try await adapter.pullRequests(for: ["window-mode", "kelpie-no-such-branch"], in: repo)
        let merged = try #require(found["window-mode"])
        let threads = try await adapter.threads(of: [merged.id])

        #expect(found.count == 1)
        #expect(merged.number == 1)
        #expect(merged.status == .merged)
        #expect(merged.details.repository == "acme/status-tray")
        #expect(threads[merged.id] == ReviewThreadTally(unresolved: 0, unresolvedByBots: 0))
    }
}

private struct GitFixtureFailure: Error {
    let status: Int32
}
