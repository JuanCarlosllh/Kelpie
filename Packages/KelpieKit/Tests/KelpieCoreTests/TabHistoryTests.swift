@testable import KelpieCore
import Testing

/// The window selects the tab that Back returns, and the next sync follows it.
private struct Session {
    var workspace = Workspace()
    var history = TabHistory()

    mutating func follow() {
        history.follow(workspace)
    }

    mutating func visit(_ terminal: TerminalID) throws {
        try workspace.selectTerminal(terminal)
        follow()
    }

    mutating func back() throws -> TerminalID? {
        guard let id = history.goBack() else { return nil }
        try visit(id)
        return id
    }

    mutating func forward() throws -> TerminalID? {
        guard let id = history.goForward() else { return nil }
        try visit(id)
        return id
    }

    mutating func scratchpad(_ terminals: TerminalID...) {
        for terminal in terminals {
            workspace.attach(terminal, to: .scratchpad)
        }
    }
}

struct TabHistoryTests {
    private let one = TerminalID(rawValue: 1)
    private let two = TerminalID(rawValue: 2)
    private let three = TerminalID(rawValue: 3)

    @Test func backReturnsTheTabOfAnotherSpaceAndForwardUndoesIt() throws {
        var session = Session()
        let project = session.workspace.add(folder: "/work/app")
        session.workspace.attach(one, to: .project(project))
        session.scratchpad(two)
        try session.visit(one)
        try session.visit(two)

        #expect(try session.back() == one)
        #expect(session.workspace.selected == .project(project))
        #expect(session.history.canGoForward)
        #expect(try session.forward() == two)
        #expect(session.workspace.selected == .scratchpad)
        #expect(!session.history.canGoForward)
    }

    @Test func aNewTabAfterBackDropsTheForwardEntries() throws {
        var session = Session()
        session.scratchpad(one, two, three)
        try session.visit(one)
        try session.visit(two)
        _ = try session.back()

        try session.visit(three)

        #expect(!session.history.canGoForward)
        #expect(try session.back() == one)
    }

    @Test func aClosedTabIsNeverAStop() throws {
        var session = Session()
        session.scratchpad(one, two, three)
        try session.visit(one)
        try session.visit(two)
        try session.visit(three)

        session.workspace.detach(two)
        session.follow()

        #expect(try session.back() == one)
        #expect(!session.history.canGoBack)
    }

    @Test func closingTheTabBetweenTwoVisitsOfOneTabLeavesOneStop() throws {
        var session = Session()
        session.scratchpad(one, two)
        try session.visit(one)
        try session.visit(two)
        try session.visit(one)

        session.workspace.detach(two)
        session.follow()

        #expect(!session.history.canGoBack)
        #expect(!session.history.canGoForward)
    }

    @Test func removingAProjectDropsAllItsTabs() throws {
        var session = Session()
        let project = session.workspace.add(folder: "/work/app")
        session.workspace.attach(one, to: .project(project))
        session.workspace.attach(two, to: .project(project))
        session.scratchpad(three)
        try session.visit(one)
        try session.visit(two)
        try session.visit(three)

        _ = try session.workspace.remove(project)
        session.follow()

        #expect(!session.history.canGoBack)
    }

    /// Its terminals run until git has checked the worktree again, but Back must not lead into a folder being removed.
    @Test func aWorktreeBeingDeletedDropsItsTabs() throws {
        var session = Session()
        let project = session.workspace.add(folder: "/work/app")
        let feature = Worktree(path: "/w/app/feature", head: "abc1234", branch: "feature", isPrunable: false)
        session.workspace.update([Worktree(path: "/work/app", head: "abc1234", branch: "main", isPrunable: false), feature], of: project)
        session.workspace.attach(one, to: .worktree(feature.path))
        session.scratchpad(two)
        try session.visit(one)
        try session.visit(two)

        _ = try session.workspace.beginDeletion(of: feature.path)
        session.follow()

        #expect(!session.history.canGoBack)
        #expect(session.history.goBack() == nil)
    }

    /// A space with no tabs is no stop, so leaving the last tab for it is like a visit that Back undoes.
    @Test func backFromASpaceWithNoTabsReturnsTheLastTab() throws {
        var session = Session()
        session.scratchpad(one, two)
        try session.visit(one)
        try session.visit(two)
        _ = try session.back()

        let empty = session.workspace.add(folder: "/work/empty")
        session.follow()

        #expect(session.workspace.selected == .project(empty))
        #expect(!session.history.canGoForward)
        #expect(try session.back() == one)
        #expect(!session.history.canGoForward)
    }

    /// A title change runs a sync on the same tab.
    @Test func followingTheSameTabAgainAddsNothing() throws {
        var session = Session()
        session.scratchpad(one, two)
        try session.visit(one)
        session.follow()
        session.follow()
        try session.visit(two)

        #expect(try session.back() == one)
        #expect(!session.history.canGoBack)
    }

    @Test func theHistoryKeepsOnlyTheNewestVisits() throws {
        var session = Session()
        session.scratchpad(one, two)
        for visitNumber in 0 ..< 150 {
            try session.visit(visitNumber.isMultiple(of: 2) ? one : two)
        }

        var steps = 0
        while try session.back() != nil {
            steps += 1
        }

        #expect(steps == TabHistory.limit - 1)
    }
}
