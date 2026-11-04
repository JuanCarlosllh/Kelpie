import AppKit
import Foundation
import KelpieCore
@testable import KelpieUI
import Testing

private let now = Date(timeIntervalSince1970: 1_800_000_000)
private let space = Space.worktree("/w/feature")

private func file(_ path: String, _ status: ChangeStatus = .modified) -> FileChange {
    FileChange(path: path, previousPath: nil, status: status, additions: 3, deletions: 1)
}

/// The outline must show exactly the rows the content holds, in its order, or a click opens a different diff than the one under the pointer.
@MainActor
struct SourceControlOutlineTests {
    private let work = file("Sources/Section.swift")
    private let notes = file("notes.txt", .untracked)
    private let recorder = Recorder()

    private func content(uncommitted: [FileChange]? = nil, minutesLater: Double = 0) -> SourceControlContent {
        let commits = [
            BranchCommit(hash: "9f8e7d6aaaa", author: "K", date: now, parents: ["a", "b"], subject: "merge main", files: []),
            BranchCommit(hash: "a1b2c3dbbbb", author: "K", date: now, parents: ["a"], subject: "add notes", files: [notes]),
        ]
        let changes = SpaceChanges(
            head: "h",
            branch: "feature",
            base: ChangeBase(name: "main", mergeBase: "m"),
            uncommitted: uncommitted ?? [work],
            commits: commits,
            commitCount: 205,
            branchFiles: [notes, work],
        )
        return SourceControlContent(changes, problem: nil, now: now.addingTimeInterval(minutesLater * 60))
    }

    private func outline(
        showing content: SourceControlContent,
        in space: Space = space,
    ) -> (SourceControlOutline.Coordinator, NSOutlineView) {
        let coordinator = SourceControlOutline.Coordinator { recorder.actions.append($0) }
        let outline = SourceControlOutline.makeOutline(coordinator: coordinator)
        coordinator.update(content, space: space, in: outline)
        return (coordinator, outline)
    }

    private func rows(in outline: NSOutlineView) -> [String] {
        (0 ..< outline.numberOfRows).compactMap { row in
            switch (outline.item(atRow: row) as? ChangeNode)?.kind {
            case let .section(section)?: "§ \(section.title)"
            case let .file(file)?: file.change.path
            case let .commit(commit)?: commit.subject
            case let .more(text)?: text
            case nil: nil
            }
        }
    }

    private func row(_ title: String, in outline: NSOutlineView) throws -> Int {
        try #require(rows(in: outline).firstIndex(of: title))
    }

    @Test func rowsFollowTheSectionsWithCommitsAndTheWholeBranchClosed() {
        let (_, outline) = outline(showing: content())

        #expect(rows(in: outline) == [
            "§ Uncommitted Changes", "Sources/Section.swift",
            "§ Commits", "merge main", "add notes", "203 more commits",
            "§ Whole Branch",
        ])
    }

    @Test func onlyFilesAndCommitsThatOpenADiffCanBeSelected() {
        let (coordinator, outline) = outline(showing: content())
        let selectable = (0 ..< outline.numberOfRows).filter { coordinator.outlineView(outline, shouldSelectItem: outline.item(atRow: $0) as Any) }

        #expect(selectable.map { rows(in: outline)[$0] } == ["Sources/Section.swift", "add notes"])
    }

    /// AppKit's group rows drew their titles dark on the inspector glass, so sections are plain rows that a click on the title opens and closes.
    @Test func aClickOnASectionTitleClosesAndOpensIt() {
        let (coordinator, outline) = outline(showing: content())

        coordinator.click(row: 0, count: 1, in: outline)
        #expect(rows(in: outline).prefix(2) == ["§ Uncommitted Changes", "§ Commits"])
        coordinator.click(row: 0, count: 1, in: outline)
        #expect(rows(in: outline).prefix(2) == ["§ Uncommitted Changes", "Sources/Section.swift"])
        #expect(recorder.actions.isEmpty)
    }

    @Test func aCommitOpensToItsFilesAndAMergeHasNoneToOpen() throws {
        let (coordinator, outline) = outline(showing: content())
        let merge = try outline.item(atRow: row("merge main", in: outline))
        let commit = try outline.item(atRow: row("add notes", in: outline))

        #expect(!coordinator.outlineView(outline, isItemExpandable: merge as Any))
        outline.expandItem(commit)

        #expect(rows(in: outline).contains("notes.txt"))
    }

    /// A refresh lands every 500 ms while an agent writes, so it must not take away the row the user is reading.
    @Test func theSelectionAndTheOpenCommitsSurviveARefresh() throws {
        let (coordinator, outline) = outline(showing: content())
        try outline.expandItem(outline.item(atRow: row("add notes", in: outline)))
        try outline.selectRowIndexes([row("Sources/Section.swift", in: outline)], byExtendingSelection: false)

        coordinator.update(content(uncommitted: [file("A.swift"), work], minutesLater: 5), space: space, in: outline)

        #expect(rows(in: outline).contains("notes.txt"))
        #expect(rows(in: outline)[outline.selectedRow] == "Sources/Section.swift")
    }

    @Test func aClosedSectionStaysClosedAfterARefresh() {
        let (coordinator, outline) = outline(showing: content())
        outline.collapseItem(outline.item(atRow: 0))

        coordinator.update(content(minutesLater: 5), space: space, in: outline)

        #expect(rows(in: outline).prefix(2) == ["§ Uncommitted Changes", "§ Commits"])
    }

    @Test func anotherSpaceStartsWithoutASelectionOrOpenCommits() throws {
        let (coordinator, outline) = outline(showing: content())
        try outline.expandItem(outline.item(atRow: row("add notes", in: outline)))
        try outline.selectRowIndexes([row("Sources/Section.swift", in: outline)], byExtendingSelection: false)

        coordinator.update(content(), space: .worktree("/w/other"), in: outline)

        #expect(outline.selectedRow == -1)
        #expect(!rows(in: outline).contains("notes.txt"))
    }

    @Test func aFileRowPreviewsOrKeepsItsDiffAndACommitRowItsReview() throws {
        let (coordinator, outline) = outline(showing: content())
        let fileRow = try row("Sources/Section.swift", in: outline)
        let commitRow = try row("add notes", in: outline)
        let shown = try #require(content().uncommitted.files.first)

        #expect(coordinator.preview(ofRow: fileRow, in: outline) == .preview(shown))
        #expect(coordinator.keep(ofRow: fileRow, in: outline) == .keep(shown))
        #expect(coordinator.preview(ofRow: commitRow, in: outline) == .previewReview(.commit("a1b2c3dbbbb")))
        #expect(coordinator.keep(ofRow: commitRow, in: outline) == .review(.commit("a1b2c3dbbbb")))
        #expect(coordinator.preview(ofRow: 0, in: outline) == nil)
        #expect(try coordinator.keep(ofRow: row("merge main", in: outline), in: outline) == nil)
    }

    @Test func aClickPreviewsAndADoubleClickKeeps() throws {
        let (coordinator, outline) = outline(showing: content())
        let fileRow = try row("Sources/Section.swift", in: outline)
        let shown = try #require(content().uncommitted.files.first)

        coordinator.click(row: fileRow, count: 1, in: outline)
        coordinator.click(row: fileRow, count: 2, in: outline)

        #expect(recorder.actions == [.preview(shown), .keep(shown)])
    }

    /// Arrow keys walk the list as Xcode's navigator does, while a refresh restoring the selection must open nothing.
    @Test func onlyASelectionMovedByTheKeysPreviews() throws {
        let (coordinator, outline) = outline(showing: content())
        try outline.selectRowIndexes([row("add notes", in: outline)], byExtendingSelection: false)

        coordinator.selectionChanged(fromKeys: false, in: outline)
        coordinator.update(content(minutesLater: 5), space: space, in: outline)
        coordinator.selectionChanged(fromKeys: true, in: outline)

        #expect(recorder.actions == [.previewReview(.commit("a1b2c3dbbbb"))])
    }

    @Test func returnKeepsTheSelectedRowAndEscapeLeaves() throws {
        let (_, outline) = outline(showing: content())
        let view = try #require(outline as? InspectorOutlineView)
        try outline.selectRowIndexes([row("Sources/Section.swift", in: outline)], byExtendingSelection: false)
        let shown = try #require(content().uncommitted.files.first)

        view.keyDown(with: key(36))
        view.keyDown(with: key(53))

        #expect(recorder.actions == [.keep(shown), .leave])
    }

    @Test(arguments: [
        ("Sources/Section.swift", ["Open Diff", "Open File"]),
        ("add notes", ["Review Commit"]),
        ("merge main", []),
        ("§ Uncommitted Changes", ["Review Uncommitted Changes"]),
        ("§ Commits", []),
        ("§ Whole Branch", ["Review Branch"]),
    ])
    func eachRowOffersItsActionsInItsMenu(title: String, items: [String]) throws {
        let (coordinator, outline) = outline(showing: content())

        #expect(try coordinator.menuItems(forRow: row(title, in: outline), in: outline).map(\.title) == items)
    }

    @Test func aMenuItemRunsItsActionAndADeletedFileCannotOpen() throws {
        let gone = FileChange(path: "gone.swift", previousPath: nil, status: .deleted, additions: 0, deletions: 4)
        let (coordinator, outline) = outline(showing: content(uncommitted: [gone]))
        let items = try coordinator.menuItems(forRow: row("gone.swift", in: outline), in: outline)
        let shown = try #require(content(uncommitted: [gone]).uncommitted.files.first)

        #expect(items.map(\.isEnabled) == [true, false])
        coordinator.choose(items[0])
        #expect(recorder.actions == [.keep(shown)])
    }

    private func key(_ code: UInt16) -> NSEvent {
        NSEvent.keyEvent(
            with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: 0,
            context: nil, characters: "", charactersIgnoringModifiers: "", isARepeat: false, keyCode: code,
        )!
    }
}

@MainActor
private final class Recorder {
    var actions: [ChangeAction] = []
}
