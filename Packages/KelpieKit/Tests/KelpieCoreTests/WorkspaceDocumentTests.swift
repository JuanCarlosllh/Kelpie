@testable import KelpieCore
import Testing

/// A file tab must behave like any tab in the panes, keep its own identity, and open in the space whose folder holds the file.
struct WorkspaceDocumentTests {
    private let app = ProjectID(rawValue: 1)
    private let feature = "/w/app/feature"

    private func repository() -> Workspace {
        var workspace = Workspace()
        workspace.add(folder: "/work/app")
        workspace.update([
            Worktree(path: "/work/app", head: "abc1234", branch: "main", isPrunable: false),
            Worktree(path: feature, head: "abc1234", branch: "feature", isPrunable: false),
        ], of: app)
        return workspace
    }

    private func details(_: TabID) -> TerminalDetails {
        TerminalDetails(folder: "/", title: "zsh", hasExited: false)
    }

    @Test func documentsAndTerminalsShareOneNumberSpace() {
        var workspace = Workspace()

        let first = workspace.newTerminal().id
        let document = workspace.newDocument(.file, at: "/work/a.swift")
        let second = workspace.newTerminal().id

        #expect([first, document, second].map(\.rawValue) == [1, 2, 3])
        #expect(workspace.document(document) == SavedDocument(id: document, kind: .file, location: "/work/a.swift"))
        #expect(workspace.document(first) == nil)
    }

    @Test func aDocumentSplitsMovesAndClosesLikeATerminal() throws {
        var workspace = Workspace()
        let terminal = workspace.newTerminal().id
        let document = workspace.newDocument(.file, at: "/work/a.swift")
        workspace.attach(terminal, to: .scratchpad)
        workspace.attach(document, to: .scratchpad)

        try workspace.split(nil, side: .right, with: document)
        let right = try #require(workspace.layout(of: .scratchpad).pane(of: document)?.id)
        try workspace.move(terminal, to: right, index: 0)
        #expect(workspace.layout(of: .scratchpad).pane(right)?.tabs == [terminal, document])

        workspace.detach(document)
        #expect(workspace.terminals(in: .scratchpad) == [terminal])
        #expect(workspace.document(document) == nil)
    }

    @Test func theLayoutSavesDocumentsApartFromTerminals() {
        var workspace = repository()
        let terminal = workspace.newTerminal().id
        let document = workspace.newDocument(.file, at: "/work/app/main.swift")
        workspace.attach(terminal, to: .project(app))
        workspace.attach(document, to: .project(app))

        let saved = workspace.layout(details: details)

        #expect(saved.terminals.map(\.id) == [terminal])
        #expect(saved.documents == [SavedDocument(id: document, kind: .file, location: "/work/app/main.swift")])
        #expect(saved.lastTerminalID == document.rawValue)
    }

    @Test func aTabIsFoundByKindAndLocationInAnySpace() {
        var workspace = repository()
        let document = workspace.newDocument(.file, at: "\(feature)/a.swift")
        workspace.attach(document, to: .worktree(feature))

        #expect(workspace.selected == .project(app))
        #expect(workspace.tab(.file, at: "\(feature)/a.swift") == document)
        #expect(workspace.tab(.file, at: "\(feature)/b.swift") == nil)
        #expect(workspace.tab(TabKind(rawValue: "image"), at: "\(feature)/a.swift") == nil)
    }

    @Test(arguments: [
        ("/w/app/feature/Sources/a.swift", Space.worktree("/w/app/feature")),
        ("/work/app/README.md", Space.project(ProjectID(rawValue: 1))),
        ("/work/app/packages/web/index.ts", Space.project(ProjectID(rawValue: 2))),
        ("/work/application/x.swift", Space.scratchpad),
        ("/etc/hosts", Space.scratchpad),
    ])
    func aFileOpensInTheWorktreeThenTheDeepestProjectThenTheScratchpad(path: String, space: Space) {
        var workspace = repository()
        workspace.add(folder: "/work/app/packages/web")

        #expect(workspace.space(containing: path) == space)
    }
}
