import Foundation
@testable import KelpieCore
import Testing

struct LayoutRestoreTests {
    private let app = ProjectID(rawValue: 1)
    private let folder = "/work/app"
    private let feature = "/w/app/feature"
    private let home = "/Users/me"

    private var projects: [Project] {
        [Project(id: app, name: "app", folder: folder)]
    }

    private func terminal(_ number: Int) -> TerminalID {
        TerminalID(rawValue: number)
    }

    private func pane(_ number: Int) -> PaneID {
        PaneID(rawValue: number)
    }

    private func session(_ number: Int) -> SessionID {
        SessionID(rawValue: String(format: "%012x", number))!
    }

    private func leaf(_ id: Int, _ tabs: [Int], selected: Int? = nil) -> PaneNode {
        .pane(Pane(id: pane(id), tabs: tabs.map(terminal), selected: terminal(selected ?? tabs[0])))
    }

    private func entry(_ number: Int, folder: String = "/f", hasExited: Bool = false) -> SavedTerminal {
        SavedTerminal(id: terminal(number), session: session(number), folder: folder, title: "t\(number)", hasExited: hasExited)
    }

    private func record(_ number: Int, folder: String, started: TimeInterval = 0) -> SessionRecord {
        SessionRecord(id: session(number), version: 1, hostPID: 10, childPID: 11, started: Date(timeIntervalSince1970: started), folder: folder, command: nil)
    }

    private func space(_ kind: SavedSpace.Kind, _ root: PaneNode, focused: Int, owner: String? = nil) -> SavedSpace {
        let layout = PaneLayout(root: root, focused: pane(focused))
        return switch kind {
        case .orchestrator, .scratchpad: SavedSpace(kind: kind, folder: nil, path: nil, layout: layout)
        case .project: SavedSpace(kind: kind, folder: owner ?? folder, path: nil, layout: layout)
        case .worktree: SavedSpace(kind: kind, folder: owner ?? folder, path: feature, layout: layout)
        }
    }

    private func restoring(
        _ layout: SavedLayout,
        running: [SessionRecord],
        existing: Set<String> = ["/f", "/work/app", "/w/app/feature", "/Users/me"],
    ) -> LayoutRestore {
        layout.restoring(running: running, projects: projects, home: home, documentExists: { _ in false }, folderExists: { existing.contains($0) })
    }

    @Test func aListedTerminalWhoseHostRunsReconnectsUnchanged() {
        let saved = SavedLayout(
            lastTerminalID: 3,
            lastPaneID: 2,
            spaces: [space(.scratchpad, leaf(1, [1, 2], selected: 2), focused: 1), space(.project, leaf(2, [3]), focused: 2)],
            terminals: [entry(1), entry(2), entry(3)],
        )

        let result = restoring(saved, running: [record(1, folder: "/f"), record(2, folder: "/f"), record(3, folder: "/f")])

        #expect(result.layout == saved)
        #expect(result.fresh.isEmpty)
    }

    @Test(arguments: [
        (["/work/app/sub", "/work/app"], "/work/app/sub"),
        (["/work/app"], "/work/app"),
        ([], "/Users/me"),
    ])
    func aListedTerminalWhoseHostIsGoneStartsFreshInTheBestFolderThatExists(existing: [String], expected: String) {
        let saved = SavedLayout(
            lastTerminalID: 1,
            lastPaneID: 1,
            spaces: [space(.project, leaf(1, [1]), focused: 1)],
            terminals: [entry(1, folder: "/work/app/sub")],
        )

        let result = restoring(saved, running: [], existing: Set(existing))

        #expect(result.fresh == [terminal(1)])
        #expect(result.layout.terminals == [SavedTerminal(id: terminal(1), session: session(1), folder: expected, title: "t1", hasExited: false)])
        #expect(result.layout.spaces == saved.spaces)
    }

    /// A running host reports its own agent, so only a tab that starts fresh resumes the saved one.
    @Test func aFreshTerminalKeepsItsAgentToResumeAndARunningOneLeavesItToItsHost() {
        let agent = SavedAgent(kind: AgentKind(rawValue: "claude"), session: "one", folder: "/work/app", options: [])
        let terminals = [1, 2].map {
            SavedTerminal(id: terminal($0), session: session($0), folder: "/f", title: "t\($0)", hasExited: false, agent: agent)
        }
        let saved = SavedLayout(lastTerminalID: 2, lastPaneID: 1, spaces: [space(.scratchpad, leaf(1, [1, 2]), focused: 1)], terminals: terminals)

        let result = restoring(saved, running: [record(1, folder: "/f")])

        #expect(result.fresh == [terminal(2)])
        #expect(result.layout.terminals.map(\.agent) == [nil, agent])
    }

    @Test func theOrchestratorWhoseHostIsGoneStaysInItsSpaceAndKeepsItsAgentToResume() {
        let agent = SavedAgent(kind: AgentKind(rawValue: "claude"), session: "boss", folder: "/f", options: ["--plugin-dir", "/p"])
        let entry = SavedTerminal(id: terminal(1), session: session(1), folder: "/f", title: "claude", hasExited: false, agent: agent)
        let saved = SavedLayout(lastTerminalID: 1, lastPaneID: 1, spaces: [space(.orchestrator, leaf(1, [1]), focused: 1)], terminals: [entry])

        let result = restoring(saved, running: [])

        #expect(result.fresh == [terminal(1)])
        #expect(result.layout.spaces.map(\.kind) == [.orchestrator])
        #expect(result.layout.terminals.map(\.agent) == [agent])
    }

    @Test func anExitedTabWithoutAHostIsDroppedAndItsEmptyPaneCollapsesIntoTheSibling() {
        let root = PaneNode.split(.right, ratio: 0.3, first: leaf(1, [1, 2]), second: leaf(2, [3]))
        let saved = SavedLayout(
            lastTerminalID: 3,
            lastPaneID: 2,
            spaces: [space(.scratchpad, root, focused: 2)],
            terminals: [entry(1), entry(2, hasExited: true), entry(3, hasExited: true)],
        )

        let result = restoring(saved, running: [record(1, folder: "/f")])

        #expect(result.layout.spaces.map(\.layout.root) == [leaf(1, [1])])
        #expect(result.layout.spaces.map(\.layout.focused) == [pane(1)])
        #expect(result.layout.terminals == [entry(1)])
        #expect(result.fresh.isEmpty)
    }

    @Test func aSpaceLeftWithoutTabsIsRemoved() {
        let saved = SavedLayout(
            lastTerminalID: 2,
            lastPaneID: 2,
            spaces: [space(.scratchpad, leaf(1, [1]), focused: 1), space(.project, leaf(2, [2]), focused: 2)],
            terminals: [entry(1), entry(2, hasExited: true)],
        )

        let result = restoring(saved, running: [record(1, folder: "/f")])

        #expect(result.layout.spaces.map(\.kind) == [.scratchpad])
    }

    @Test func aRunningUnlistedHostJoinsTheSpaceOfItsFolderAsTheLastTabOfTheFocusedPaneInStartOrder() {
        let saved = SavedLayout(
            lastTerminalID: 4,
            lastPaneID: 2,
            spaces: [space(.scratchpad, leaf(1, [1]), focused: 1), space(.project, leaf(2, [3, 4], selected: 3), focused: 2)],
            terminals: [entry(1), entry(3), entry(4)],
        )
        let running = [
            record(1, folder: "/f"),
            record(3, folder: "/f"),
            record(4, folder: "/f"),
            record(8, folder: folder, started: 20),
            record(9, folder: folder, started: 10),
        ]

        let result = restoring(saved, running: running)

        #expect(result.layout.spaces[1].layout.root == leaf(2, [3, 4, 5, 6], selected: 3))
        #expect(result.layout.spaces[0].layout.root == leaf(1, [1]))
        #expect(result.layout.lastTerminalID == 6)
        #expect(result.layout.lastPaneID == 2)
        #expect(result.layout.terminals.suffix(2) == [
            SavedTerminal(id: terminal(5), session: session(9), folder: folder, title: "app", hasExited: false),
            SavedTerminal(id: terminal(6), session: session(8), folder: folder, title: "app", hasExited: false),
        ])
        #expect(result.fresh.isEmpty)
    }

    @Test func aRunningUnlistedHostInAWorktreeFolderJoinsTheWorktreeSpace() {
        let saved = SavedLayout(lastTerminalID: 1, lastPaneID: 1, spaces: [space(.worktree, leaf(1, [1]), focused: 1)], terminals: [entry(1)])

        let result = restoring(saved, running: [record(1, folder: "/f"), record(7, folder: feature)])

        #expect(result.layout.spaces.map(\.layout.root) == [leaf(1, [1, 2])])
        #expect(result.layout.terminals.last?.title == "feature")
    }

    @Test func aRunningUnlistedHostOfAProjectWithoutALayoutOpensThatProjectSpace() {
        let saved = SavedLayout(lastTerminalID: 1, lastPaneID: 1, spaces: [space(.scratchpad, leaf(1, [1]), focused: 1)], terminals: [entry(1)])

        let result = restoring(saved, running: [record(1, folder: "/f"), record(7, folder: folder)])

        #expect(result.layout.spaces.count == 2)
        #expect(result.layout.spaces[1].kind == .project)
        #expect(result.layout.spaces[1].folder == folder)
        #expect(result.layout.spaces[1].layout.root == leaf(2, [2]))
        #expect(result.layout.spaces[1].layout.focused == pane(2))
    }

    @Test func aRunningUnlistedHostInAnUnknownFolderOpensANewScratchpadPane() {
        let saved = SavedLayout(lastTerminalID: 1, lastPaneID: 3, spaces: [space(.project, leaf(3, [1]), focused: 3)], terminals: [entry(1)])

        let result = restoring(saved, running: [record(1, folder: "/f"), record(7, folder: "/elsewhere/tool")])

        let scratchpad = result.layout.spaces.first { $0.kind == .scratchpad }
        #expect(scratchpad?.layout.root == leaf(4, [2]))
        #expect(scratchpad?.layout.focused == pane(4))
        #expect(result.layout.lastPaneID == 4)
        #expect(result.layout.lastTerminalID == 2)
        #expect(result.layout.terminals.last == SavedTerminal(id: terminal(2), session: session(7), folder: "/elsewhere/tool", title: "tool", hasExited: false))
    }

    @Test func aSpaceWhoseProjectIsGoneIsRemovedAndItsRunningTerminalBecomesAnOrphan() {
        let saved = SavedLayout(
            lastTerminalID: 3,
            lastPaneID: 2,
            spaces: [space(.project, leaf(1, [1, 2]), focused: 1, owner: "/gone"), space(.scratchpad, leaf(2, [3]), focused: 2)],
            terminals: [entry(1, folder: "/gone/x"), entry(2), entry(3)],
        )

        let result = restoring(saved, running: [record(1, folder: "/gone/x"), record(3, folder: "/f")])

        #expect(result.layout.spaces.map(\.kind) == [.scratchpad])
        #expect(result.layout.spaces[0].layout.root == leaf(2, [3, 4], selected: 3))
        #expect(result.layout.terminals.map(\.id) == [terminal(3), terminal(4)])
        #expect(result.layout.terminals.last?.session == session(1))
        #expect(result.fresh.isEmpty)
    }

    @Test func aWorktreeSpaceWhoseFolderIsGoneIsRemoved() {
        let saved = SavedLayout(lastTerminalID: 1, lastPaneID: 1, spaces: [space(.worktree, leaf(1, [1]), focused: 1)], terminals: [entry(1)])

        let result = restoring(saved, running: [], existing: ["/f", folder])

        #expect(result.layout.spaces.isEmpty)
        #expect(result.layout.terminals.isEmpty)
    }

    @Test func theRestoredLayoutFeedsAWorkspaceWithoutLosingATerminal() {
        let saved = SavedLayout(
            lastTerminalID: 3,
            lastPaneID: 2,
            spaces: [space(.scratchpad, leaf(1, [1, 2]), focused: 1), space(.project, leaf(2, [3]), focused: 2)],
            terminals: [entry(1), entry(2), entry(3, hasExited: true)],
        )

        let result = restoring(saved, running: [record(1, folder: "/f"), record(7, folder: folder)])
        var workspace = Workspace(saved: SavedWorkspace(lastProjectID: 1, projects: projects), layout: result.layout)

        #expect(workspace.terminals(in: .scratchpad) == [terminal(1), terminal(2)])
        #expect(workspace.terminals(in: .project(app)) == [terminal(4)])
        #expect(workspace.session(of: terminal(4)) == session(7))
        #expect(workspace.session(of: terminal(2)) == session(2))
        #expect(workspace.session(of: terminal(3)) == nil)
        #expect(result.fresh == [terminal(2)])
        #expect(workspace.newTerminal().id == terminal(5))
    }
}
