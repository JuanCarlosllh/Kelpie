import KelpieCore
import Testing

struct OwnedWorktreesTests {
    private let head = "c8c2bc3ecbeef4417a58cf7bbce4d3d2fb37d6a2"

    private func tree(_ path: String, prunable: Bool = false) -> Worktree {
        Worktree(path: path, head: head, branch: nil, isPrunable: prunable)
    }

    /// Two projects in one repository list the same worktrees, and each worktree is a space of only the older project.
    private func monorepo() -> Workspace {
        var workspace = Workspace()
        workspace.add(folder: "/work/mono/web")
        workspace.add(folder: "/work/mono/api")
        workspace.add(folder: "/work/tool")
        let shared = [tree("/work/mono"), tree("/trees/mono/a"), tree("/trees/mono/b"), tree("/trees/mono/gone", prunable: true)]
        workspace.update(shared, of: workspace.projects[0].id)
        workspace.update(shared, of: workspace.projects[1].id)
        workspace.update([tree("/work/tool"), tree("/trees/tool/x")], of: workspace.projects[2].id)
        return workspace
    }

    @Test func oneAnswerForEveryProjectMatchesAskingTheOwnerOfEachWorktree() {
        let workspace = monorepo()
        let owned = workspace.ownedWorktrees()
        for project in workspace.projects {
            let asked = workspace.worktrees(of: project.id).filter { workspace.project(of: .worktree($0.path)) == project.id }
            #expect(owned[project.id] == asked)
        }
    }

    @Test func theOlderProjectOwnsASharedWorktreeAndAPrunableOneWithoutTerminalsIsNoSpace() {
        let workspace = monorepo()
        let owned = workspace.ownedWorktrees()
        #expect(owned[workspace.projects[0].id]?.map(\.path) == ["/trees/mono/a", "/trees/mono/b"])
        #expect(owned[workspace.projects[1].id] == [])
        #expect(owned[workspace.projects[2].id]?.map(\.path) == ["/trees/tool/x"])
    }
}
