import Foundation
@testable import KelpieControl
import KelpieCore
import Testing

struct WireFormatTests {
    private static let snapshot = AppSnapshot(
        version: "0.1 (1)",
        windows: [WindowSnapshot(number: 42, title: "Kelpie", subtitle: "main", isKey: true, frame: CGRect(x: 10, y: 20, width: 800, height: 600))],
        projects: [Project(id: ProjectID(rawValue: 1), name: "kelpie", folder: "/work/kelpie")],
        selectedProject: ProjectID(rawValue: 1),
        terminals: [TerminalSnapshot(
            id: TerminalID(rawValue: 2),
            project: ProjectID(rawValue: 1),
            title: "zsh",
            workingDirectory: "/tmp",
            exitCode: 3,
            isFocused: true,
            pane: PaneID(rawValue: 4),
        )],
        layouts: [
            LayoutSnapshot(project: nil, root: nil, focusedPane: nil, zoomedPane: nil),
            LayoutSnapshot(
                project: ProjectID(rawValue: 1),
                root: .split(
                    .down,
                    ratio: 0.25,
                    first: .pane(Pane(id: PaneID(rawValue: 4), tabs: [TerminalID(rawValue: 2), TerminalID(rawValue: 5)], selected: TerminalID(rawValue: 2))),
                    second: .pane(Pane(id: PaneID(rawValue: 6), tabs: [TerminalID(rawValue: 7)], selected: TerminalID(rawValue: 7))),
                ),
                focusedPane: PaneID(rawValue: 4),
                zoomedPane: PaneID(rawValue: 4),
            ),
        ],
    )

    static let requests: [ControlRequest] = [
        .ping,
        .state,
        .commands,
        .invoke(id: "window.new", arguments: ["focus": "true"]),
        .screenshot(window: nil),
        .screenshot(window: 42),
        .terminalText(terminal: nil, lines: nil),
        .terminalText(terminal: TerminalID(rawValue: 2), lines: 50),
    ]

    static let responses: [ControlResponse] = [
        .pong(version: "0.1 (1)", pid: 123, bundlePath: "/Applications/Kelpie.app"),
        .state(snapshot: snapshot),
        .commands(descriptors: [CommandDescriptor(id: "window.new", title: "New Window")]),
        .invoked(id: "window.new"),
        .screenshot(png: Data([0x89, 0x50, 0x4E, 0x47])),
        .failure(reason: .unknownCommand(id: "nope")),
        .failure(reason: .invalidArguments(reason: "missing focus")),
        .failure(reason: .commandFailed(reason: "boom")),
        .failure(reason: .malformedRequest(reason: "not JSON")),
        .failure(reason: .noWindow),
        .failure(reason: .expired),
        .terminalText(text: "line 1\nline 2", truncated: true),
        .failure(reason: .noTerminal),
        .failure(reason: .unknownTerminal(id: TerminalID(rawValue: 99))),
    ]

    @Test(arguments: requests)
    func everyRequestSurvivesTheWire(_ request: ControlRequest) throws {
        let line = try LineCodec.encode(request)
        #expect(try LineCodec.decode(ControlRequest.self, from: line, maxBytes: LineCodec.maxRequestBytes) == request)
    }

    @Test(arguments: responses)
    func everyResponseSurvivesTheWire(_ response: ControlResponse) throws {
        let line = try LineCodec.encode(response)
        #expect(try LineCodec.decode(ControlResponse.self, from: line, maxBytes: LineCodec.maxResponseBytes) == response)
    }

    @Test func pinnedRequestJSONStillDecodesSoOlderClientsKeepWorking() throws {
        let line = Data(#"{"invoke":{"arguments":{"focus":"true"},"id":"window.new"}}"#.utf8)

        let request = try LineCodec.decode(ControlRequest.self, from: line, maxBytes: LineCodec.maxRequestBytes)

        #expect(request == .invoke(id: "window.new", arguments: ["focus": "true"]))
    }

    @Test func pinnedTerminalTextRequestStillDecodes() throws {
        let line = Data(#"{"terminalText":{"lines":50,"terminal":2}}"#.utf8)

        let request = try LineCodec.decode(ControlRequest.self, from: line, maxBytes: LineCodec.maxRequestBytes)

        #expect(request == .terminalText(terminal: TerminalID(rawValue: 2), lines: 50))
    }

    @Test func responsesEncodeToPinnedJSON() throws {
        let line = try LineCodec.encode(ControlResponse.invoked(id: "window.new"))

        #expect(String(bytes: line, encoding: .utf8) == #"{"invoked":{"id":"window.new"}}"# + "\n")
    }

    @Test func stateEncodesToPinnedJSONSoScriptsCanReadProjectsAndTheScratchpad() throws {
        let snapshot = AppSnapshot(
            version: "1",
            windows: [],
            projects: [Project(id: ProjectID(rawValue: 1), name: "kelpie", folder: "/work/kelpie")],
            selectedProject: nil,
            terminals: [
                TerminalSnapshot(
                    id: TerminalID(rawValue: 2),
                    project: ProjectID(rawValue: 1),
                    title: "zsh",
                    workingDirectory: "/work/kelpie",
                    exitCode: 3,
                    isFocused: false,
                    hasActivity: true,
                ),
                TerminalSnapshot(
                    id: TerminalID(rawValue: 3),
                    project: nil,
                    title: "sh",
                    workingDirectory: "/",
                    exitCode: nil,
                    isFocused: true,
                    session: SessionID(rawValue: "0123456789ab"),
                ),
            ],
        )

        let line = try LineCodec.encode(ControlResponse.state(snapshot: snapshot))

        #expect(String(bytes: line, encoding: .utf8) == #"{"state":{"snapshot":{"documents":[],"#
            + #""layouts":[],"projects":[{"folder":"/work/kelpie","id":1,"name":"kelpie"}],"#
            + #""terminals":[{"exitCode":3,"hasActivity":true,"id":2,"isFocused":false,"project":1,"title":"zsh","workingDirectory":"/work/kelpie"},"#
            + #"{"hasActivity":false,"id":3,"isFocused":true,"session":"0123456789ab","title":"sh","workingDirectory":"/"}],"#
            + #""version":"1","windows":[],"worktrees":[]}}}"# + "\n")
    }

    @Test func layoutsEncodeToPinnedJSONSoScriptsCanWalkThePaneTree() throws {
        let tabs = { (ids: [Int]) in ids.map { TerminalID(rawValue: $0) } }
        let layout = LayoutSnapshot(
            project: ProjectID(rawValue: 1),
            root: .split(
                .right,
                ratio: 0.5,
                first: .pane(Pane(id: PaneID(rawValue: 1), tabs: tabs([2, 4]), selected: TerminalID(rawValue: 4))),
                second: .pane(Pane(id: PaneID(rawValue: 3), tabs: tabs([5]), selected: TerminalID(rawValue: 5))),
            ),
            focusedPane: PaneID(rawValue: 3),
            zoomedPane: nil,
        )
        let terminal = TerminalSnapshot(
            id: TerminalID(rawValue: 5),
            project: ProjectID(rawValue: 1),
            title: "sh",
            workingDirectory: "/",
            exitCode: nil,
            isFocused: true,
            pane: PaneID(rawValue: 3),
        )

        let line = try LineCodec.encode(AppSnapshot(version: "1", windows: [], terminals: [terminal], layouts: [layout]))

        #expect(String(bytes: line, encoding: .utf8) == #"{"documents":[],"#
            + #""layouts":[{"focusedPane":3,"project":1,"root":{"first":{"pane":1,"selected":4,"tabs":[2,4]},"#
            + #""ratio":0.5,"second":{"pane":3,"selected":5,"tabs":[5]},"split":"right"}}],"projects":[],"#
            + #""terminals":[{"hasActivity":false,"id":5,"isFocused":true,"pane":3,"project":1,"title":"sh","workingDirectory":"/"}],"#
            + #""version":"1","windows":[],"worktrees":[]}"# + "\n")
    }

    @Test func worktreesEncodeToPinnedJSONSoScriptsCanFindTheirSpacesAndTerminals() throws {
        let app = ProjectID(rawValue: 1)
        let path = "/w/app/acme-1-try-it"
        let snapshot = AppSnapshot(
            version: "1",
            windows: [],
            selectedProject: app,
            selectedWorktree: path,
            terminals: [TerminalSnapshot(
                id: TerminalID(rawValue: 5),
                project: app,
                title: "sh",
                workingDirectory: path,
                exitCode: nil,
                isFocused: true,
                worktree: path,
            )],
            layouts: [LayoutSnapshot(space: .worktree(path), project: app, layout: PaneLayout())],
            worktrees: [
                WorktreeSnapshot(
                    project: app,
                    worktree: Worktree(path: "/work/app", head: "abc", branch: "main", isPrunable: false),
                    isBase: true,
                    isMissing: false,
                ),
                WorktreeSnapshot(
                    project: app,
                    worktree: Worktree(path: path, head: "def", branch: nil, isPrunable: false),
                    isBase: false,
                    isMissing: true,
                    isDeleting: true,
                ),
            ],
        )

        let line = try LineCodec.encode(snapshot)

        #expect(String(bytes: line, encoding: .utf8) == #"{"documents":[],"#
            + #""layouts":[{"project":1,"worktree":"/w/app/acme-1-try-it"}],"projects":[],"selectedProject":1,"#
            + #""selectedWorktree":"/w/app/acme-1-try-it","terminals":[{"hasActivity":false,"id":5,"isFocused":true,"project":1,"title":"sh","#
            + #""workingDirectory":"/w/app/acme-1-try-it","worktree":"/w/app/acme-1-try-it"}],"version":"1","windows":[],"worktrees":["#
            + #"{"branch":"main","head":"abc","isBase":true,"isDeleting":false,"isMissing":false,"name":"app","path":"/work/app","project":1},"#
            + #"{"head":"def","isBase":false,"isDeleting":true,"isMissing":true,"name":"acme-1-try-it","path":"/w/app/acme-1-try-it","project":1}]}"# + "\n")
    }

    private func pullRequestLine(_ details: PullRequestDetails) throws -> String? {
        let pullRequest = try PullRequest(
            id: "PR_12",
            number: 12,
            title: "Add the thing",
            url: #require(URL(string: "https://github.com/acme/app/pull/12")),
            state: .open,
            isDraft: false,
            updatedAt: Date(timeIntervalSince1970: 0),
            mergeable: .mergeable,
            mergeState: .clean,
            checks: .failure,
            details: details,
        )
        let base = Worktree(path: "/work/app", head: "abc", branch: "main", isPrunable: false)
        let worktree = WorktreeSnapshot(project: ProjectID(rawValue: 1), worktree: base, isBase: true, isMissing: false, pullRequest: pullRequest)
        return try String(bytes: LineCodec.encode(AppSnapshot(version: "1", windows: [], worktrees: [worktree])), encoding: .utf8)
    }

    @Test func aWorktreeReportsItsPullRequestSoScriptsCanReadItsStatus() throws {
        let details = PullRequestDetails(
            repository: "acme/app",
            baseBranch: "main",
            author: "ana",
            reviewDecision: .changesRequested,
            additions: 471,
            deletions: 4,
            checkCounts: CheckCounts(passed: 5, failed: 1),
        )

        #expect(try pullRequestLine(details) == #"{"documents":[],"layouts":[],"projects":[],"terminals":[],"version":"1","windows":[],"worktrees":["#
            + #"{"branch":"main","head":"abc","isBase":true,"isDeleting":false,"isMissing":false,"name":"app","path":"/work/app","project":1,"#
            + #""pullRequest":{"additions":471,"author":"ana","baseBranch":"main","checks":{"failed":1,"passed":5,"pending":0,"skipped":0},"#
            + #""deletions":4,"number":12,"repository":"acme/app","reviewDecision":"changesRequested","status":"checksFailing","#
            + #""title":"Add the thing","url":"https://github.com/acme/app/pull/12"}}]}"# + "\n")
    }

    /// A missing value stays out, so a script never reads an empty login or a zero count as real.
    @Test func aPullRequestWithoutAuthorReviewOrChecksLeavesThemOut() throws {
        let details = PullRequestDetails(
            repository: "acme/app", baseBranch: "main", author: nil, reviewDecision: nil, additions: 0, deletions: 0, checkCounts: nil,
        )

        let line = try #require(try pullRequestLine(details))

        #expect(![#""author":"#, #""reviewDecision":"#, #""checks":"#].contains { line.contains($0) })
        #expect(line.contains(#""additions":0"#))
    }

    @Test func aWindowReportsThePullRequestCardItShows() throws {
        let card = PullRequestCardSnapshot(window: 43, space: "/w/app/x", number: 639, isPinned: true)
        let window = WindowSnapshot(number: 42, title: "Kelpie", isKey: true, frame: .zero, pullRequestCard: card)

        let line = try LineCodec.encode(AppSnapshot(version: "1", windows: [window]))

        #expect(String(bytes: line, encoding: .utf8)?.contains(#""pullRequestCard":{"isPinned":true,"number":639,"space":"/w/app/x","window":43}"#) == true)
    }

    @Test func binaryPayloadsNeverBreakLineFraming() throws {
        let line = try LineCodec.encode(ControlResponse.screenshot(png: Data([0x0A, 0x89, 0x0A, 0x0D])))

        #expect(line.filter { $0 == 0x0A }.count == 1)
        #expect(line.last == 0x0A)
    }

    @Test func oversizedLinesAreRejectedBeforeDecoding() {
        let line = Data(repeating: 0x20, count: LineCodec.maxRequestBytes + 1)

        #expect(throws: LineCodecError.tooLong(bytes: LineCodec.maxRequestBytes + 1)) {
            try LineCodec.decode(ControlRequest.self, from: line, maxBytes: LineCodec.maxRequestBytes)
        }
    }

    @Test func garbageIsReportedAsMalformed() {
        #expect {
            try LineCodec.decode(ControlRequest.self, from: Data("not json\n".utf8), maxBytes: LineCodec.maxRequestBytes)
        } throws: { error in
            if case LineCodecError.malformed = error { true } else { false }
        }
    }
}
