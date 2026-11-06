import Foundation
@testable import KelpieCore
import Testing

/// An extension page that an update closes, taken from a real workspace and put back into it.
struct WorkspaceRestoreTests {
    @Test("Catches: a page that was alone in its pane lost once the pane closed, or put back in front of the user's tab")
    func aPageAloneInItsPaneComesBackBesideTheUsersTab() throws {
        var workspace = Workspace()
        let terminal = workspace.newTerminal().id
        workspace.attach(terminal, to: .scratchpad)
        let page = workspace.newDocument(.browser, at: "webkit-extension://abc/options.html")
        try workspace.split(nil, side: .right, with: page)
        try workspace.selectTerminal(terminal)
        let place = try #require(workspace.place(of: page))
        workspace.detach(page)
        #expect(workspace.layout(of: .scratchpad).panes.count == 1)

        let back = workspace.newDocument(.browser, at: "webkit-extension://abc/options.html")
        workspace.restore(back, at: place)

        #expect(workspace.layout(of: .scratchpad).terminals.contains(back))
        #expect(workspace.focusedTerminal == terminal)
        #expect(workspace.selected == .scratchpad)
    }

    @Test("Catches: a page put back in another pane than its own, selected where it was not, or moving the focus and the zoom")
    func aPageComesBackInItsPaneSelectedOnlyWhereItWas() throws {
        var workspace = Workspace()
        let left = workspace.newTerminal().id
        workspace.attach(left, to: .scratchpad)
        let neighbour = workspace.newTerminal().id
        try workspace.split(nil, side: .right, with: neighbour)
        let page = workspace.newDocument(.browser, at: "webkit-extension://abc/options.html")
        let right = try #require(workspace.layout(of: .scratchpad).pane(of: neighbour)?.id)
        try workspace.open(page, in: right)
        try workspace.selectTerminal(left)
        try workspace.toggleZoom(nil)
        let zoomed = workspace.layout(of: .scratchpad).zoomed
        let place = try #require(workspace.place(of: page))
        #expect(place.pane == right && place.isSelected)
        workspace.detach(page)

        let back = workspace.newDocument(.browser, at: "webkit-extension://abc/options.html")
        workspace.restore(back, at: place)

        let layout = workspace.layout(of: .scratchpad)
        #expect(layout.pane(of: back)?.id == right)
        #expect(layout.pane(right)?.selected == back)
        #expect(workspace.focusedTerminal == left)
        #expect(layout.zoomed == zoomed && zoomed != nil)

        let hidden = workspace.newDocument(.browser, at: "webkit-extension://abc/popup.html")
        workspace.restore(hidden, at: TabPlace(space: .scratchpad, pane: right, isSelected: false))
        #expect(workspace.layout(of: .scratchpad).pane(right)?.selected == back)
    }

    @Test("Catches: a page of another space that comes back by switching the user to that space")
    func aPageOfAnotherSpaceLeavesTheSelectedSpace() throws {
        var workspace = Workspace()
        let project = workspace.add(folder: "/tmp/kelpie-restore")
        let terminal = workspace.newTerminal().id
        workspace.attach(terminal, to: .scratchpad)
        try workspace.select(.scratchpad)
        let page = workspace.newDocument(.browser, at: "webkit-extension://abc/options.html")
        workspace.attach(page, to: .project(project))
        let place = try #require(workspace.place(of: page))
        workspace.detach(page)

        let back = workspace.newDocument(.browser, at: "webkit-extension://abc/options.html")
        workspace.restore(back, at: place)

        #expect(workspace.space(of: back) == .project(project))
        #expect(workspace.selected == .scratchpad)
        #expect(workspace.focusedTerminal == terminal)
    }

    @Test("Catches: a page whose space went away put back into a space the sidebar no longer lists, where nobody sees it")
    func aPageOfAGoneSpaceLandsInTheSelectedSpace() throws {
        var workspace = Workspace()
        let project = workspace.add(folder: "/tmp/kelpie-restore")
        let path = "/tmp/kelpie-restore-feature"
        let base = Worktree(path: "/tmp/kelpie-restore", head: "a", branch: "main", isPrunable: false)
        workspace.update([base, Worktree(path: path, head: "b", branch: "feature", isPrunable: false)], of: project)
        let page = workspace.newDocument(.browser, at: "webkit-extension://abc/options.html")
        workspace.attach(page, to: .worktree(path))
        let place = try #require(workspace.place(of: page))
        workspace.detach(page)
        workspace.update([base], of: project)
        #expect(!workspace.contains(.worktree(path)))

        let back = workspace.newDocument(.browser, at: "webkit-extension://abc/options.html")
        workspace.restore(back, at: place)

        #expect(workspace.space(of: back) == workspace.selected)
    }

    @Test("Catches: a space left empty by the update that gets its pages back in the selected space or loses one")
    func aSpaceOfOnlyPagesComesBackWhole() throws {
        var workspace = Workspace()
        let project = workspace.add(folder: "/tmp/kelpie-restore-pages")
        let first = workspace.newDocument(.browser, at: "webkit-extension://abc/options.html")
        workspace.attach(first, to: .project(project))
        let second = workspace.newDocument(.browser, at: "webkit-extension://abc/popup.html")
        workspace.attach(second, to: .project(project))
        try workspace.select(.scratchpad)
        var closed: [TabPlace?] = []
        for id in [first, second] {
            closed.append(workspace.place(of: id))
            workspace.detach(id)
        }
        for (id, place) in zip([first, second], closed) { workspace.restore(id, at: place) }
        #expect(workspace.selected == .scratchpad)
        #expect(Set(workspace.layout(of: .project(project)).terminals) == [first, second])
        #expect(workspace.layout(of: .scratchpad).terminals.isEmpty)
    }

    @Test("Catches: a pane of only extension pages that comes back with the first page shown, not the one the user viewed")
    func theViewedPageOfAPaneOfOnlyPagesStaysSelected() throws {
        var workspace = Workspace()
        let first = workspace.newDocument(.browser, at: "webkit-extension://abc/options.html")
        workspace.attach(first, to: .scratchpad)
        let second = workspace.newDocument(.browser, at: "webkit-extension://abc/popup.html")
        workspace.attach(second, to: .scratchpad)
        try workspace.selectTerminal(second)
        var closed: [TabPlace?] = []
        for id in [first, second] {
            closed.append(workspace.place(of: id))
            workspace.detach(id)
        }
        for (id, place) in zip([first, second], closed) { workspace.restore(id, at: place) }
        let layout = workspace.layout(of: .scratchpad)
        #expect(layout.panes.count == 1)
        #expect(layout.panes.first?.selected == second)
    }
}
