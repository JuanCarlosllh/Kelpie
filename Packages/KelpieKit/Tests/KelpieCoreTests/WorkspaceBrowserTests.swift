import Foundation
@testable import KelpieCore
import Testing

/// A link clicked in a terminal opens beside that terminal, which keeps the keys, and later links share one browser pane.
struct WorkspaceBrowserTests {
    @Test func aLinkSplitsRightOfItsTerminalEvenWhenAnotherPaneHasTheKeys() throws {
        var workspace = Workspace()
        let terminal = workspace.newTerminal().id
        workspace.attach(terminal, to: .scratchpad)
        let other = workspace.newTerminal().id
        try workspace.split(nil, side: .down, with: other)
        let terminalPane = try #require(workspace.layout(of: .scratchpad).pane(of: terminal)?.id)
        let focus = workspace.layout(of: .scratchpad).focused
        let browser = workspace.newDocument(.browser, at: "http://localhost:3000")

        try workspace.openBrowser(browser, beside: terminal)

        let layout = workspace.layout(of: .scratchpad)
        #expect(layout.panes.count == 3)
        #expect(layout.focused == focus)
        let browserPane = try #require(layout.pane(of: browser)?.id)
        #expect(layout.frames(in: CGRect(x: 0, y: 0, width: 100, height: 100)).panes[browserPane]?.minY
            == layout.frames(in: CGRect(x: 0, y: 0, width: 100, height: 100)).panes[terminalPane]?.minY)
    }

    @Test func laterLinksJoinTheBrowserPaneAndNeverReuseATab() throws {
        var workspace = Workspace()
        let terminal = workspace.newTerminal().id
        workspace.attach(terminal, to: .scratchpad)
        let first = workspace.newDocument(.browser, at: "http://localhost:3000")
        let second = workspace.newDocument(.browser, at: "http://localhost:3000")

        try workspace.openBrowser(first, beside: terminal)
        try workspace.openBrowser(second, beside: terminal)

        let layout = workspace.layout(of: .scratchpad)
        #expect(first != second)
        #expect(layout.panes.count == 2)
        #expect(layout.pane(of: second)?.id == layout.pane(of: first)?.id)
        #expect(layout.focusedTerminal == terminal)
    }

    @Test func aZoomedTerminalShowsTheBrowserItOpened() throws {
        var workspace = Workspace()
        let terminal = workspace.newTerminal().id
        workspace.attach(terminal, to: .scratchpad)
        let other = workspace.newTerminal().id
        try workspace.split(nil, side: .right, with: other)
        try workspace.selectTerminal(terminal)
        try workspace.toggleZoom(nil)
        let browser = workspace.newDocument(.browser, at: "http://localhost:3000")

        try workspace.openBrowser(browser, beside: terminal)

        #expect(workspace.layout(of: .scratchpad).zoomed == nil)
    }

    @Test func anUnknownTerminalFails() {
        var workspace = Workspace()
        let browser = workspace.newDocument(.browser, at: "about:blank")

        #expect(throws: CommandError.self) { try workspace.openBrowser(browser, beside: TabID(rawValue: 99)) }
    }
}

extension WorkspaceBrowserTests {
    // Catches: a browser opened beside a terminal of another space landing in the selected space
    @Test func aLinkLandsInTheSpaceOfItsTerminalNotTheSelectedOne() throws {
        var workspace = Workspace()
        workspace.add(folder: "/work/app")
        workspace.update([
            Worktree(path: "/work/app", head: "abc", branch: "main", isPrunable: false),
            Worktree(path: "/w/app/feature", head: "abc", branch: "f", isPrunable: false),
        ], of: ProjectID(rawValue: 1))
        let terminal = workspace.newTerminal().id
        workspace.attach(terminal, to: .worktree("/w/app/feature"))
        let scratchpad = workspace.layout(of: .scratchpad)
        let browser = workspace.newDocument(.browser, at: "http://localhost:3000")

        try workspace.openBrowser(browser, beside: terminal)

        #expect(workspace.layout(of: .scratchpad) == scratchpad)
        #expect(workspace.layout(of: .worktree("/w/app/feature")).pane(of: browser) != nil)
    }

    // Catches: a browser that splits to the left of its terminal, so links open on the wrong side
    @Test func aLinkOpensToTheRightOfItsTerminal() throws {
        var workspace = Workspace()
        let terminal = workspace.newTerminal().id
        workspace.attach(terminal, to: .scratchpad)
        let browser = workspace.newDocument(.browser, at: "http://localhost:3000")

        try workspace.openBrowser(browser, beside: terminal)

        let layout = workspace.layout(of: .scratchpad)
        let frames = layout.frames(in: CGRect(x: 0, y: 0, width: 100, height: 100)).panes
        let terminalPane = try #require(layout.pane(of: terminal)?.id)
        let browserPane = try #require(layout.pane(of: browser)?.id)
        let terminalFrame = try #require(frames[terminalPane])
        let browserFrame = try #require(frames[browserPane])
        #expect(browserFrame.minX >= terminalFrame.maxX)
    }

    // Catches: a failed open that leaves a half-edited layout or a stray pane behind
    @Test func aFailedLinkLeavesTheWorkspaceAsItWas() {
        var workspace = Workspace()
        let terminal = workspace.newTerminal().id
        workspace.attach(terminal, to: .scratchpad)
        let browser = workspace.newDocument(.browser, at: "about:blank")
        let before = workspace

        #expect(throws: CommandError.self) { try workspace.openBrowser(browser, beside: TabID(rawValue: 99)) }
        #expect(workspace == before)
    }

    // Catches: a link from a terminal that is not focused moving the keys to the browser pane or the clicked terminal
    @Test func aLinkFromAnUnfocusedTerminalWithABrowserOpenKeepsTheKeysAndTheBrowserPane() throws {
        var workspace = Workspace()
        let first = workspace.newTerminal().id
        workspace.attach(first, to: .scratchpad)
        let second = workspace.newTerminal().id
        try workspace.split(nil, side: .down, with: second)
        let one = workspace.newDocument(.browser, at: "http://localhost:3000")
        try workspace.openBrowser(one, beside: first)
        try workspace.selectTerminal(second)
        let focus = workspace.layout(of: .scratchpad).focused
        let two = workspace.newDocument(.browser, at: "http://localhost:3001")

        try workspace.openBrowser(two, beside: first)

        let layout = workspace.layout(of: .scratchpad)
        #expect(layout.focused == focus)
        #expect(layout.focusedTerminal == second)
        #expect(layout.panes.count == 3)
        #expect(layout.pane(of: two)?.selected == two)
    }
}
