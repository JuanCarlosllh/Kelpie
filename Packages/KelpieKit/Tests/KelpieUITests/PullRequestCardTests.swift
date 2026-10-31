import AppKit
import KelpieCore
@testable import KelpieUI
import Testing

/// The card must never take the keys, or typing into an agent would land in the card.
@MainActor
struct PullRequestCardTests {
    private let app = Project(id: ProjectID(rawValue: 1), name: "app", folder: "/work/app")
    private let feature = Space.worktree("/w/app/feature")
    private let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 600, height: 400), styleMask: [.titled], backing: .buffered, defer: false)
    private let terminal = NSTextView(frame: NSRect(x: 300, y: 0, width: 300, height: 400))
    private let anchor = CardAnchorView(frame: NSRect(x: 200, y: 300, width: 14, height: 14))
    private let model = WorkspaceModel()

    init() {
        let content = NSView(frame: NSRect(x: 0, y: 0, width: 600, height: 400))
        content.addSubview(terminal)
        window.contentView = content
        window.makeFirstResponder(terminal)
        model.projects = [app]
        model.repositories = [app.id: repository(withPullRequests: true)]
        anchor.connect(to: model.pullRequestCard, space: feature)
        content.addSubview(anchor)
    }

    private func repository(withPullRequests: Bool) -> RepositoryRows {
        let found = withPullRequests ? ["main": pullRequest(1), "feature": pullRequest(7)] : [:]
        let worktree = Worktree(path: "/w/app/feature", head: "def5678", branch: "feature", isPrunable: false)
        return RepositoryRows(
            base: Worktree(path: "/work/app", head: "abc1234", branch: "main", isPrunable: false),
            worktrees: [WorktreeRow(worktree, isMissing: false, pullRequests: found)],
            pullRequests: found,
        )
    }

    @Test func theCardWindowNeverTakesTheKeysFromTheTerminal() throws {
        model.pullRequestCard.toggle(feature)
        let panel = try #require(model.pullRequestCard.panel)

        #expect(!panel.canBecomeKey)
        #expect(!panel.canBecomeMain)
        #expect(window.firstResponder === terminal)
    }

    /// A child window moves with the main window and stays above it.
    @Test func theCardIsAChildOfTheMainWindowUntilDismissed() throws {
        model.pullRequestCard.toggle(feature)
        let panel = try #require(model.pullRequestCard.panel)
        #expect(window.childWindows?.contains(panel) == true)

        model.pullRequestCard.dismiss()

        #expect(window.childWindows?.contains(panel) != true)
        #expect(model.pullRequestCard.shown == nil)
    }

    @Test func theCardSitsRightOfItsGlyph() throws {
        model.pullRequestCard.toggle(feature)
        let panel = try #require(model.pullRequestCard.panel)
        let glyph = window.convertToScreen(anchor.convert(anchor.bounds, to: nil))

        #expect(abs(panel.frame.minX - (glyph.maxX + CardPlacement.gap)) < 0.5)
        #expect(abs(panel.frame.width - PullRequestCard.width) < 0.5)
    }

    @Test func aGlyphThatLeavesTheSidebarTakesItsCardAlong() {
        model.pullRequestCard.toggle(feature)

        anchor.removeFromSuperview()

        #expect(model.pullRequestCard.shown == nil)
    }

    @Test func aPullRequestThatGoesAwayTakesItsCardAlong() {
        model.pullRequestCard.toggle(feature)

        model.repositories = [app.id: repository(withPullRequests: false)]
        model.pullRequestCard.layout()

        #expect(model.pullRequestCard.shown == nil)
    }

    @Test func aSpaceWithoutAGlyphShowsNoCard() {
        model.pullRequestCard.toggle(.project(app.id))

        #expect(model.pullRequestCard.shown == nil)
    }

    @Test func theModelFindsThePullRequestOfEachSpace() {
        #expect(model.pullRequest(of: .project(app.id)) == pullRequest(1))
        #expect(model.pullRequest(of: feature) == pullRequest(7))
        #expect(model.pullRequest(of: .scratchpad) == nil)
        #expect(model.pullRequest(of: .worktree("/w/app/other")) == nil)
    }
}
