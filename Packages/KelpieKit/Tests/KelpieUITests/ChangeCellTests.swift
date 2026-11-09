import AppKit
import Foundation
import KelpieCore
@testable import KelpieUI
import Testing

/// The inspector runs from 220 to 400 pt, and at every width a row must stay on one line with its name readable.
@MainActor
struct ChangeCellTests {
    private let coordinator = SourceControlOutline.Coordinator { _ in }

    private func file(_ path: String, previous: String? = nil, _ status: ChangeStatus = .modified) -> SourceControlContent.File {
        SourceControlContent.File(
            change: FileChange(path: path, previousPath: previous, status: status, additions: 21, deletions: 1),
            scope: .uncommitted,
        )
    }

    private func commit(merge: Bool = false) -> SourceControlContent.Commit {
        SourceControlContent.Commit(
            hash: "a1b2c3dbbbb", subject: "add the diff parser", age: "2h", isMerge: merge, files: [], additions: 30, deletions: 5,
        )
    }

    private func cell<Cell: NSView>(_ kind: ChangeNode.Kind, width: Double, as _: Cell.Type) throws -> Cell {
        let outline = SourceControlOutline.makeOutline(coordinator: coordinator)
        let view = ChangeCells.view(for: ChangeNode(id: "n", kind: kind), in: outline, owner: nil)
        view.frame = NSRect(x: 0, y: 0, width: width, height: ChangeCells.height(of: kind, rowHeight: 24))
        view.layoutSubtreeIfNeeded()
        return try #require(view as? Cell)
    }

    @Test func aWideRowShowsTheFolderCountsAndLetter() throws {
        let cell = try cell(.file(file(".cfg/workspace-layout-state.json")), width: 400, as: FileChangeCell.self)

        #expect(!cell.folder.isHidden)
        #expect(!cell.counts.isHidden)
        #expect(cell.counts.stringValue == "+21 −1")
        #expect(cell.letter.stringValue == "M")
    }

    @Test func aNarrowRowDropsTheFolderAndKeepsTheCountsWhole() throws {
        let cell = try cell(.file(file(".cfg/workspace-layout-state.json")), width: 220, as: FileChangeCell.self)
        let name = try #require(cell.textField)

        #expect(cell.folder.isHidden)
        #expect(!cell.counts.isHidden)
        #expect(cell.counts.frame.width >= cell.counts.fittingSize.width)
        #expect(cell.counts.frame.height <= cell.counts.fittingSize.height)
        #expect(name.frame.maxX <= cell.counts.frame.minX)
        #expect(cell.counts.frame.maxX <= cell.letter.frame.minX)
    }

    @Test func aShortNameKeepsItsFolderBesideItInANarrowRow() throws {
        let cell = try cell(.file(file(".cfg/app.conf")), width: 220, as: FileChangeCell.self)
        let name = try #require(cell.textField)

        #expect(!cell.folder.isHidden)
        #expect(name.frame.maxX <= cell.folder.frame.minX)
        #expect(cell.folder.frame.maxX <= cell.counts.frame.minX)
    }

    @Test func voiceOverAndTheTooltipNameTheFileAndARenameItsOldPath() throws {
        let plain = try cell(.file(file(".cfg/app.conf")), width: 280, as: FileChangeCell.self)
        let renamed = try cell(.file(file("b.swift", previous: "a.swift", .renamed)), width: 280, as: FileChangeCell.self)

        #expect(plain.accessibilityLabel() == "app.conf, Modified, in .cfg, 21 added, 1 removed")
        #expect(plain.toolTip == ".cfg/app.conf")
        #expect(renamed.toolTip == "a.swift to b.swift")
    }

    @Test func aCommitShowsItsSubjectAboveItsDetailInATallerRow() throws {
        let cell = try cell(.commit(commit()), width: 220, as: CommitChangeCell.self)
        let subject = try #require(cell.textField)

        #expect(subject.frame.minY >= cell.detail.frame.maxY)
        #expect(cell.detail.stringValue == "a1b2c3d · 2h · +30 −5")
        #expect(ChangeCells.height(of: .commit(commit()), rowHeight: 24) > 24)
        #expect(ChangeCells.height(of: .file(file("a.swift")), rowHeight: 24) == 24)
    }

    /// A merge holds main's work, not the branch's, so it reads as context.
    @Test func aMergeSubjectIsSecondary() throws {
        let merge = try cell(.commit(commit(merge: true)), width: 280, as: CommitChangeCell.self)
        let normal = try cell(.commit(commit()), width: 280, as: CommitChangeCell.self)

        #expect(merge.textField?.textColor == .secondaryLabelColor)
        #expect(normal.textField?.textColor == .labelColor)
    }
}
