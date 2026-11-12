import Foundation
@testable import KelpieCore
import Testing

struct SavedLayoutTests {
    private let app = ProjectID(rawValue: 1)
    private let folder = "/work/app"
    private let feature = "/w/app/feature"
    private let session = SessionID(rawValue: "0123456789ab")!

    private func terminal(_ number: Int) -> TerminalID {
        TerminalID(rawValue: number)
    }

    private func pane(_ number: Int) -> PaneID {
        PaneID(rawValue: number)
    }

    private func leaf(_ id: Int, _ tabs: [Int], selected: Int? = nil) -> PaneNode {
        .pane(Pane(id: pane(id), tabs: tabs.map(terminal), selected: terminal(selected ?? tabs[0])))
    }

    private func entry(_ number: Int) -> SavedTerminal {
        SavedTerminal(id: terminal(number), session: session, folder: "/f", title: "t", hasExited: false)
    }

    private func details(_ terminal: TerminalID) -> TerminalDetails {
        TerminalDetails(folder: "/f\(terminal.rawValue)", title: "t\(terminal.rawValue)", hasExited: terminal.rawValue == 2)
    }

    private var saved: SavedWorkspace {
        SavedWorkspace(lastProjectID: 1, projects: [Project(id: app, name: "app", folder: folder)], selectedProject: app)
    }

    private func space(_ kind: SavedSpace.Kind, _ root: PaneNode, focused: Int = 1, zoomed: Int? = nil) -> SavedSpace {
        let layout = PaneLayout(root: root, focused: pane(focused), zoomed: zoomed.map(pane))
        return switch kind {
        case .orchestrator, .scratchpad: SavedSpace(kind: kind, folder: nil, path: nil, layout: layout)
        case .project: SavedSpace(kind: kind, folder: folder, path: nil, layout: layout)
        case .worktree: SavedSpace(kind: kind, folder: folder, path: feature, layout: layout)
        }
    }

    private func restore(_ spaces: [SavedSpace], terminals: [Int], lastTerminalID: Int = 0, lastPaneID: Int = 0) -> Workspace {
        let layout = SavedLayout(lastTerminalID: lastTerminalID, lastPaneID: lastPaneID, spaces: spaces, terminals: terminals.map(entry))
        return Workspace(saved: saved, layout: layout)
    }

    private func encoded(_ layout: SavedLayout) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        return try encoder.encode(layout)
    }

    private func decoded(_ json: String) throws -> SavedLayout {
        try JSONDecoder().decode(SavedLayout.self, from: Data(json.utf8))
    }

    private func populated() throws -> Workspace {
        var workspace = Workspace()
        workspace.add(folder: folder)
        workspace.update(
            [Worktree(path: folder, head: "abc", branch: "main", isPrunable: false), Worktree(path: feature, head: "def", branch: nil, isPrunable: false)],
            of: app,
        )
        let ids = (0 ..< 5).map { _ in workspace.newTerminal().id }
        workspace.attach(ids[0], to: .scratchpad)
        workspace.attach(ids[1], to: .scratchpad)
        workspace.attach(ids[2], to: .project(app))
        try workspace.split(nil, side: .right, with: ids[3])
        try workspace.toggleZoom(nil)
        workspace.attach(ids[4], to: .worktree(feature))
        try workspace.select(.worktree(feature))
        return workspace
    }

    @Test func aRelaunchRestoresEveryLayoutAndSessionSoTerminalsReattachWhereTheyWere() throws {
        let original = try populated()
        let data = try encoded(original.layout(details: details))

        let restored = try Workspace(saved: original.saved, layout: JSONDecoder().decode(SavedLayout.self, from: data))

        for space in [Space.scratchpad, .project(app), .worktree(feature)] {
            #expect(restored.layout(of: space) == original.layout(of: space))
        }
        for number in 1 ... 5 {
            #expect(restored.session(of: terminal(number)) != nil)
            #expect(restored.session(of: terminal(number)) == original.session(of: terminal(number)))
        }
        #expect(restored.selected == .worktree(feature))
        #expect(restored.layout(details: details) == original.layout(details: details))
        #expect(original.layout(details: details).spaces.map(\.kind) == [.scratchpad, .project, .worktree])
    }

    @Test func newTerminalIDsNeverRepeatAfterARestore() {
        var original = Workspace()
        let ids = (0 ..< 3).map { _ in original.newTerminal().id }
        ids.forEach { original.attach($0, to: .scratchpad) }
        original.detach(ids[0])
        original.detach(ids[1])

        var restored = Workspace(saved: original.saved, layout: original.layout(details: details))

        #expect(restored.newTerminal().id == terminal(4))
        #expect(original.session(of: ids[0]) == nil)
    }

    @Test func countersRiseToTheHighestIDPresentEvenWhenTheSavedCountersAreLower() {
        var workspace = restore([space(.scratchpad, leaf(7, [9]), focused: 7)], terminals: [9], lastTerminalID: 2, lastPaneID: 3)

        #expect(workspace.newTerminal().id == terminal(10))
        workspace.attach(terminal(10), to: .project(app))
        #expect(workspace.layout(of: .project(app)).panes.map(\.id) == [pane(8)])
        #expect(workspace.layout(details: details).lastPaneID == 8)
    }

    @Test func aWorktreeSpaceRestoresBeforeGitListsItAndLeavesOnceItsTerminalsAreGone() {
        var restoredSaved = saved
        restoredSaved.selectedWorktree = feature
        let layout = SavedLayout(lastTerminalID: 1, lastPaneID: 1, spaces: [space(.worktree, leaf(1, [1]))], terminals: [entry(1)])
        var workspace = Workspace(saved: restoredSaved, layout: layout)

        #expect(workspace.worktrees(of: app).map(\.path) == [feature])
        #expect(workspace.selected == .worktree(feature))

        workspace.update([], of: app)
        #expect(workspace.contains(.worktree(feature)))
        #expect(workspace.terminals(in: .worktree(feature)) == [terminal(1)])

        workspace.detach(terminal(1))
        workspace.update([], of: app)
        #expect(!workspace.contains(.worktree(feature)))
        #expect(workspace.selected == .project(app))
    }

    @Test func aTabWithoutATerminalEntryIsRemovedAndAnEmptyPaneLeavesTheTree() {
        let root = PaneNode.split(.right, ratio: 0.3, first: leaf(1, [1, 2]), second: leaf(2, [3]))
        let workspace = restore([space(.scratchpad, root, focused: 2, zoomed: 2)], terminals: [1])

        let layout = workspace.layout(of: .scratchpad)
        #expect(layout.root == leaf(1, [1]))
        #expect(layout.focused == pane(1))
        #expect(layout.zoomed == nil)
        #expect(workspace.session(of: terminal(2)) == nil)
    }

    @Test func aTerminalEntryInNoTabIsDropped() {
        let workspace = restore([space(.scratchpad, leaf(1, [1]))], terminals: [1, 9])

        #expect(workspace.session(of: terminal(9)) == nil)
        #expect(workspace.layout(details: details).terminals.map(\.id) == [terminal(1)])
    }

    @Test func aTerminalInTwoTabsStaysOnlyInTheFirst() {
        let project = PaneNode.split(.down, ratio: 0.5, first: leaf(2, [1, 2], selected: 1), second: leaf(3, [2, 3]))
        let workspace = restore([space(.project, project, focused: 2), space(.scratchpad, leaf(1, [1]))], terminals: [1, 2, 3])

        #expect(workspace.layout(of: .scratchpad).root == leaf(1, [1]))
        #expect(workspace.layout(of: .project(app)).root == .split(.down, ratio: 0.5, first: leaf(2, [2]), second: leaf(3, [3])))
    }

    @Test func aSelectedTabThatIsNotInTheTabsBecomesTheFirstTab() {
        let workspace = restore([space(.scratchpad, leaf(1, [1, 2], selected: 3))], terminals: [1, 2])

        #expect(workspace.layout(of: .scratchpad).pane(pane(1))?.selected == terminal(1))
    }

    @Test func focusAndZoomThatPointNowhereAreReset() {
        let split = PaneNode.split(.right, ratio: 0.5, first: leaf(1, [1]), second: leaf(2, [2]))
        let workspace = restore([space(.scratchpad, split, focused: 9, zoomed: 9), space(.project, leaf(3, [3]), focused: 3, zoomed: 3)], terminals: [1, 2, 3])

        #expect(workspace.layout(of: .scratchpad).focused == pane(1))
        #expect(workspace.layout(of: .scratchpad).zoomed == nil)
        #expect(workspace.layout(of: .project(app)).zoomed == nil)
    }

    @Test(arguments: [0.05, 0.95])
    func aRatioOutsideTheLimitsBecomesHalf(ratio: Double) throws {
        let json = """
        {"version":1,"lastTerminalID":2,"lastPaneID":2,"terminals":[
        {"id":1,"session":"0123456789ab","folder":"/f","title":"t","hasExited":false},
        {"id":2,"session":"0123456789ab","folder":"/f","title":"t","hasExited":false}],
        "spaces":[{"kind":"scratchpad","layout":{"focused":1,"root":{"split":"right","ratio":\(ratio),
        "first":{"pane":1,"tabs":[1],"selected":1},"second":{"pane":2,"tabs":[2],"selected":2}}}}]}
        """
        let workspace = try Workspace(saved: saved, layout: decoded(json))

        #expect(workspace.layout(of: .scratchpad).root == .split(.right, ratio: 0.5, first: leaf(1, [1]), second: leaf(2, [2])))
    }

    @Test func entriesThatFailToDecodeAreDroppedAndTheRestLoads() throws {
        let json = """
        {"version":1,"lastTerminalID":2,"lastPaneID":2,"terminals":[
        {"id":1,"session":"NOT-A-SESSION","folder":"/f","title":"t","hasExited":false},
        {"id":2,"session":"0123456789ab","folder":"/f","title":"t","hasExited":false}],
        "spaces":[{"kind":"galaxy","layout":{"focused":2,"root":{"pane":2,"tabs":[2],"selected":2}}},
        {"kind":"scratchpad","layout":{"focused":1,"root":{"pane":1,"tabs":[1,2],"selected":1}}}]}
        """
        let layout = try decoded(json)
        let workspace = Workspace(saved: saved, layout: layout)

        #expect(layout.terminals.map(\.id) == [terminal(2)])
        #expect(layout.spaces.count == 1)
        #expect(workspace.layout(of: .scratchpad).root == leaf(1, [2]))
        #expect(workspace.session(of: terminal(1)) == nil)
        #expect(workspace.session(of: terminal(2)) == session)
    }

    @Test func aSpaceWhoseProjectFolderIsUnknownIsNotInstalled() {
        let unknown = SavedSpace(kind: .project, folder: "/gone", path: nil, layout: PaneLayout(root: leaf(1, [1]), focused: pane(1)))
        let orphan = SavedSpace(kind: .worktree, folder: "/gone", path: "/w/gone", layout: PaneLayout(root: leaf(2, [2]), focused: pane(2)))
        let workspace = restore([unknown, orphan], terminals: [1, 2])

        #expect(workspace.layout(of: .project(app)).root == nil)
        #expect(!workspace.contains(.worktree("/w/gone")))
        #expect(workspace.session(of: terminal(1)) == nil)
        #expect(workspace.layout(details: details).spaces.isEmpty)
    }

    /// A removed project hands its terminals back with their sessions still known, so the caller can end each host.
    @Test func detachForgetsTheSessionAndRemoveKeepsItUntilTheCallerDetaches() throws {
        var workspace = Workspace()
        let id = workspace.add(folder: folder)
        let placed = workspace.newTerminal()
        let unplaced = workspace.newTerminal().id
        workspace.attach(placed.id, to: .project(id))

        workspace.detach(unplaced)
        #expect(workspace.session(of: unplaced) == nil)
        #expect(try workspace.remove(id) == [placed.id])
        #expect(workspace.session(of: placed.id) == placed.session)
        workspace.detach(placed.id)
        #expect(workspace.session(of: placed.id) == nil)
    }

    @Test func theSidebarWidthSurvivesARelaunchAndAnOlderFileLoadsWithoutOne() throws {
        let layout = SavedLayout(lastTerminalID: 1, lastPaneID: 1, spaces: [space(.scratchpad, leaf(1, [1]))], terminals: [entry(1)], sidebarWidth: 312)
        let reloaded = try JSONDecoder().decode(SavedLayout.self, from: encoded(layout))

        let restored = reloaded.restoring(running: [], projects: [], home: "/h", documentExists: { _ in false }, folderExists: { _ in true })
        #expect(restored.layout.sidebarWidth == 312)
        #expect(try decoded(#"{"version":1,"lastTerminalID":0,"lastPaneID":0,"spaces":[],"terminals":[]}"#).sidebarWidth == nil)
    }

    @Test func theWorkerColumnWidthSurvivesARelaunchAndAnOlderFileLoadsWithoutOne() throws {
        let layout = SavedLayout(lastTerminalID: 1, lastPaneID: 1, spaces: [space(.scratchpad, leaf(1, [1]))], terminals: [entry(1)], workerColumnWidth: 380)
        let reloaded = try JSONDecoder().decode(SavedLayout.self, from: encoded(layout))

        let restored = reloaded.restoring(running: [], projects: [], home: "/h", documentExists: { _ in false }, folderExists: { _ in true })
        #expect(restored.layout.workerColumnWidth == 380)
        #expect(try decoded(#"{"version":1,"lastTerminalID":0,"lastPaneID":0,"spaces":[],"terminals":[]}"#).workerColumnWidth == nil)
    }

    @Test func aWorkerColumnWidthChangeIsNotWrittenAtOnce() throws {
        let before = try populated().layout(details: details)
        var after = before
        after.workerColumnWidth = 400

        #expect(after != before)
        #expect(!after.needsImmediateSave(from: before))
    }

    /// A drag reports a width on every frame, so a new width waits for the delayed save.
    @Test func aSidebarWidthChangeIsNotWrittenAtOnce() throws {
        let before = try populated().layout(details: details)
        var after = before
        after.sidebarWidth = 360

        #expect(after != before)
        #expect(!after.needsImmediateSave(from: before))
    }

    private func agent(_ session: String) -> SavedAgent {
        SavedAgent(kind: AgentKind(rawValue: "claude"), session: session, folder: "/work/app", options: ["--chrome"])
    }

    private func details(agent: SavedAgent?) -> (TerminalID) -> TerminalDetails {
        { TerminalDetails(folder: "/f", title: "t", hasExited: false, agent: $0.rawValue == 1 ? agent : nil) }
    }

    /// A restart ends every host, so the agent of a tab must be in the file to come back.
    @Test func theAgentOfATabSurvivesARelaunchAndAnOlderEntryLoadsWithoutOne() throws {
        let layout = try populated().layout(details: details(agent: agent("one")))
        let reloaded = try JSONDecoder().decode(SavedLayout.self, from: encoded(layout))
        let older = try decoded("""
        {"version":1,"lastTerminalID":1,"lastPaneID":1,"terminals":[
        {"id":1,"session":"0123456789ab","folder":"/f","title":"t","hasExited":false}],"spaces":[]}
        """)

        #expect(reloaded.terminals.first { $0.id == terminal(1) }?.agent == agent("one"))
        #expect(older.terminals.map(\.agent) == [nil])
    }

    /// `/clear` and a quit agent change what a restart resumes, so they are written at once. A state change is not saved.
    @Test func aNewOrEndedAgentSessionIsWrittenAtOnce() throws {
        let workspace = try populated()
        let none = workspace.layout(details: details(agent: nil))
        let one = workspace.layout(details: details(agent: agent("one")))
        let two = workspace.layout(details: details(agent: agent("two")))

        #expect(one.needsImmediateSave(from: none))
        #expect(two.needsImmediateSave(from: one))
        #expect(none.needsImmediateSave(from: two))
        #expect(!one.needsImmediateSave(from: workspace.layout(details: details(agent: agent("one")))))
    }

    @Test func theEncodingIsByteIdenticalAcrossCalls() throws {
        let workspace = try populated()

        #expect(try encoded(workspace.layout(details: details)) == encoded(workspace.layout(details: details)))
    }
}

/// The sidebar's view choices, kept apart so the suite stays within the type length limit.
extension SavedLayoutTests {
    @Test func theSortAndTheGroupingSurviveARelaunchAndAnOlderFileLoadsTheDefaults() throws {
        let layout = SavedLayout(
            lastTerminalID: 1,
            lastPaneID: 1,
            spaces: [space(.scratchpad, leaf(1, [1]))],
            terminals: [entry(1)],
            projectOrder: .name,
            groupBy: .status,
        )
        let reloaded = try JSONDecoder().decode(SavedLayout.self, from: encoded(layout))

        let restored = reloaded.restoring(running: [], projects: [], home: "/h", documentExists: { _ in false }, folderExists: { _ in true })
        #expect(restored.layout.projectOrder == .name)
        #expect(restored.layout.groupBy == .status)
        let older = try decoded(#"{"version":1,"lastTerminalID":0,"lastPaneID":0,"spaces":[],"terminals":[]}"#)
        #expect(older.projectOrder == .manual)
        #expect(older.groupBy == .project)
    }

    /// A strict decode would throw, and the layout file would move aside with every tab in it.
    @Test(arguments: [#""tree""#, "3", "null"])
    func aSortOrGroupingFromANewerBuildLoadsTheDefaultAndKeepsTheTabs(value: String) throws {
        let saved = SavedLayout(
            lastTerminalID: 1,
            lastPaneID: 1,
            spaces: [space(.scratchpad, leaf(1, [1]))],
            terminals: [entry(1)],
            projectOrder: .name,
            groupBy: .none,
        )
        let json = try #require(String(bytes: encoded(saved), encoding: .utf8))
        #expect(json.contains(#""projectOrder":"name""#) && json.contains(#""groupBy":"none""#))

        let layout = try decoded(json.replacing(#""projectOrder":"name""#, with: #""projectOrder":"# + value).replacing(
            #""groupBy":"none""#,
            with: #""groupBy":"# + value,
        ))
        #expect(layout.projectOrder == .manual)
        #expect(layout.groupBy == .project)
        #expect(layout.terminals == saved.terminals)
    }
}
