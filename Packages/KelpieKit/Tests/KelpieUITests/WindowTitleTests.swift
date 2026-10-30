import KelpieCore
@testable import KelpieUI
import Testing

struct WindowTitleTests {
    private let app = ProjectID(rawValue: 1)
    private let head = "c8c2bc3ecbeef4417a58cf7bbce4d3d2fb37d6a2"
    private let feature = "/w/app/acme-1-try-it"
    private let fix = "/w/app/fix"

    private func repository() -> Workspace {
        var workspace = Workspace()
        workspace.add(folder: "/work/app")
        workspace.update([
            Worktree(path: "/work/app", head: head, branch: "main", isPrunable: false),
            Worktree(path: feature, head: head, branch: nil, isPrunable: false),
            Worktree(path: fix, head: head, branch: "ACME-2/fix", isPrunable: false),
        ], of: app)
        return workspace
    }

    @Test func aProjectShowsItsNameAboveTheBranchOfItsFolder() {
        #expect(WindowTitle(of: .project(app), in: repository()) == WindowTitle(title: "app", subtitle: "main"))
    }

    @Test func aWorktreeShowsTheBranchOfItsOwnFolderNotTheBranchOfTheProject() {
        #expect(WindowTitle(of: .worktree(fix), in: repository()) == WindowTitle(title: "app/fix", subtitle: "ACME-2/fix"))
    }

    /// A new worktree starts detached, so the commit is the only thing that tells where it is.
    @Test func aDetachedWorktreeShowsTheCommitItIsAt() {
        #expect(WindowTitle(of: .worktree(feature), in: repository()).subtitle == "detached at c8c2bc3")
    }

    @Test func theScratchpadHasNoBranchSoItShowsOneLine() {
        #expect(WindowTitle(of: .scratchpad, in: repository()) == WindowTitle(title: "Scratchpad", subtitle: ""))
    }

    @Test func aFolderOutsideGitShowsOneLine() {
        var workspace = Workspace()
        workspace.add(folder: "/work/notes")
        workspace.update(nil, of: app)

        #expect(WindowTitle(of: .project(app), in: workspace) == WindowTitle(title: "notes", subtitle: ""))
    }
}

@MainActor
struct WindowTitleViewTests {
    private func shown(_ title: WindowTitle) -> WindowTitleView {
        let view = WindowTitleView()
        view.show(title)
        view.frame.size = view.fittingSize
        view.layoutSubtreeIfNeeded()
        return view
    }

    @Test func theBranchLineSitsAGapBelowTheName() {
        let view = shown(WindowTitle(title: "app", subtitle: "main"))

        #expect(view.name.frame.minY - view.branch.frame.maxY == WindowTitleView.branchGap)
    }

    /// The toolbar centres the item, so the name must sit where a native two-line title puts it and only the branch moves.
    @Test func theNameKeepsThePlaceOfANativeTitleWithABranch() {
        let view = shown(WindowTitle(title: "app", subtitle: "main"))

        #expect(view.name.frame.maxY - view.bounds.midY == (view.name.frame.height + view.branch.frame.height) / 2)
    }

    @Test func aSpaceWithoutABranchShowsOneCentredLine() {
        let view = shown(WindowTitle(title: "Scratchpad", subtitle: ""))

        #expect(view.branch.isHidden)
        #expect(view.name.frame.midY == view.bounds.midY)
    }
}
