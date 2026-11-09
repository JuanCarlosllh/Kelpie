import Foundation
@testable import KelpieCore
import Testing

/// The browser tab extensions see as active, from a real workspace with terminals and browsers in two spaces.
struct WorkspaceExtensionTests {
    @Test("Catches: a focused browser tab that extensions do not see as active")
    func theFocusedBrowserIsActive() {
        var workspace = Workspace()
        let browser = workspace.newDocument(.browser, at: "https://a.example/")
        workspace.attach(browser, to: .scratchpad)

        #expect(workspace.activeBrowser(among: [browser], knownActive: nil) == browser)
    }

    @Test("Catches: a focused terminal reported to extensions as the active tab, or the browser they knew dropped for another one")
    func aFocusedTerminalKeepsTheBrowserExtensionsKnew() throws {
        var workspace = Workspace()
        let first = workspace.newDocument(.browser, at: "https://a.example/")
        workspace.attach(first, to: .scratchpad)
        let second = workspace.newDocument(.browser, at: "https://b.example/")
        try workspace.split(nil, side: .right, with: second)
        let terminal = workspace.newTerminal().id
        try workspace.split(nil, side: .down, with: terminal)
        #expect(workspace.focusedTerminal == terminal)

        #expect(workspace.activeBrowser(among: [first, second], knownActive: first) == first)
        #expect(workspace.activeBrowser(among: [first, second], knownActive: nil) != nil)
        #expect(workspace.activeBrowser(among: [first, second], knownActive: nil) != terminal)
    }

    @Test("Catches: a browser of another space, or one that closed, reported as active instead of one the user sees")
    func onlyAShownOpenBrowserIsActive() throws {
        var workspace = Workspace()
        let away = workspace.newDocument(.browser, at: "https://away.example/")
        workspace.attach(away, to: .scratchpad)
        let project = workspace.add(folder: "/tmp/kelpie-extension-rule")
        try workspace.select(.project(project))
        let here = workspace.newDocument(.browser, at: "https://here.example/")
        workspace.attach(here, to: .project(project))
        let closed = workspace.newDocument(.browser, at: "https://closed.example/")
        workspace.attach(closed, to: .project(project))
        try workspace.selectTerminal(closed)
        workspace.detach(closed)

        #expect(workspace.activeBrowser(among: [away, here], knownActive: closed) == here)
        #expect(workspace.activeBrowser(among: [away, here], knownActive: away) == here)
        #expect(workspace.activeBrowser(among: [away], knownActive: away) == nil)
    }

    @Test("Catches: a terminal or file tab reported as active when no browser shows")
    func noShownBrowserMeansNoActiveTab() throws {
        var workspace = Workspace()
        let terminal = workspace.newTerminal().id
        workspace.attach(terminal, to: .scratchpad)
        let file = workspace.newDocument(.file, at: "/tmp/notes.txt")
        try workspace.split(nil, side: .right, with: file)

        #expect(workspace.activeBrowser(among: [], knownActive: terminal) == nil)
    }

    @Test("Catches: the selected tab of an unfocused pane replaced by a background tab of that pane")
    func anUnfocusedPaneReportsItsSelectedBrowser() throws {
        var workspace = Workspace()
        let background = workspace.newDocument(.browser, at: "https://background.example/")
        workspace.attach(background, to: .scratchpad)
        let front = workspace.newDocument(.browser, at: "https://front.example/")
        workspace.attach(front, to: .scratchpad)
        try workspace.selectTerminal(front)
        let terminal = workspace.newTerminal().id
        try workspace.split(nil, side: .right, with: terminal)
        #expect(workspace.focusedTerminal == terminal)

        #expect(workspace.activeBrowser(among: [background, front], knownActive: nil) == front)
    }

    @Test("Catches: the browser extensions knew winning over the browser the user focused")
    func theFocusedBrowserBeatsTheKnownOne() throws {
        var workspace = Workspace()
        let known = workspace.newDocument(.browser, at: "https://known.example/")
        workspace.attach(known, to: .scratchpad)
        let focused = workspace.newDocument(.browser, at: "https://focused.example/")
        try workspace.split(nil, side: .right, with: focused)
        #expect(workspace.focusedTerminal == focused)

        #expect(workspace.activeBrowser(among: [known, focused], knownActive: known) == focused)
    }

    @Test("Catches: a focused file tab reported as active instead of the browser beside it")
    func aFocusedFileTabIsSkipped() throws {
        var workspace = Workspace()
        let browser = workspace.newDocument(.browser, at: "https://a.example/")
        workspace.attach(browser, to: .scratchpad)
        let file = workspace.newDocument(.file, at: "/tmp/notes.txt")
        try workspace.split(nil, side: .right, with: file)
        #expect(workspace.focusedTerminal == file)

        #expect(workspace.activeBrowser(among: [browser], knownActive: nil) == browser)
        #expect(workspace.activeBrowser(among: [browser], knownActive: file) == browser)
    }

    @Test("Catches: the browser of the project space reported while a worktree space of the same project is selected")
    func aWorktreeSpaceReportsItsOwnBrowser() throws {
        var workspace = Workspace()
        let project = workspace.add(folder: "/tmp/kelpie-extension-worktree")
        let path = "/tmp/kelpie-extension-worktree-feature"
        let main = Worktree(path: "/tmp/kelpie-extension-worktree", head: "a", branch: "main", isPrunable: false)
        let feature = Worktree(path: path, head: "b", branch: "feature", isPrunable: false)
        workspace.update([main, feature], of: project)
        let baseTab = workspace.newDocument(.browser, at: "https://base.example/")
        workspace.attach(baseTab, to: .project(project))
        let featureTab = workspace.newDocument(.browser, at: "https://feature.example/")
        workspace.attach(featureTab, to: .worktree(path))
        try workspace.select(.worktree(path))
        #expect(workspace.selected == .worktree(path))

        #expect(workspace.activeBrowser(among: [baseTab, featureTab], knownActive: baseTab) == featureTab)
        #expect(workspace.activeBrowser(among: [baseTab], knownActive: baseTab) == nil)
    }

    @Test("Catches: the browser extensions knew replaced by the first browser pane when a terminal has the focus")
    func theKnownBrowserBeatsPaneOrder() throws {
        var workspace = Workspace()
        let first = workspace.newDocument(.browser, at: "https://first.example/")
        workspace.attach(first, to: .scratchpad)
        let second = workspace.newDocument(.browser, at: "https://second.example/")
        try workspace.split(nil, side: .right, with: second)
        let terminal = workspace.newTerminal().id
        try workspace.split(nil, side: .down, with: terminal)
        #expect(workspace.focusedTerminal == terminal)

        #expect(workspace.activeBrowser(among: [first, second], knownActive: second) == second)
        #expect(workspace.activeBrowser(among: [first, second], knownActive: nil) == first)
    }
}
