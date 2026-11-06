import CoreGraphics
import Foundation
import KelpieCore
@testable import KelpieUI
import Testing

struct ProjectDragTests {
    private let app = Project(id: ProjectID(rawValue: 1), name: "app", folder: "/work/app")
    private let notes = Project(id: ProjectID(rawValue: 2), name: "notes", folder: "/work/notes")
    private let three = ProjectID(rawValue: 3)
    private let groups: [ClosedRange<CGFloat>] = [40 ... 104, 116 ... 148]

    @Test func aPayloadFromThisProcessNamesItsProject() {
        #expect(ProjectDrag.project(in: ProjectDrag(project: three, pid: 100).data, pid: 100) == three)
    }

    @Test func aPayloadFromAnotherKelpieATabOrGarbageMovesNothing() {
        #expect(ProjectDrag.project(in: ProjectDrag(project: three, pid: 200).data, pid: 100) == nil)
        #expect(ProjectDrag.project(in: TerminalDrag(terminal: TerminalID(rawValue: 3), pid: 100).data, pid: 100) == nil)
        #expect(ProjectDrag.project(in: Data("3".utf8), pid: 100) == nil)
        #expect(ProjectDrag.project(in: nil, pid: 100) == nil)
    }

    /// An unmeasured project row would shift every later slot, so then nothing can be dropped.
    @Test func aGroupRunsFromItsProjectRowToTheBottomOfItsLastMeasuredChild() {
        let rows: [SidebarRow] = [
            .header(app, isExpanded: true, isBusy: false),
            .base(app, label: "main", pullRequest: nil),
            .project(notes, isMissing: false),
        ]
        let frames = [
            rows[0].id: CGRect(x: 0, y: 40, width: 200, height: 32),
            rows[1].id: CGRect(x: 0, y: 72, width: 200, height: 32),
            rows[2].id: CGRect(x: 0, y: 116, width: 200, height: 32),
        ]

        #expect(ProjectDrag.groups(of: rows, frames: frames) == groups)
        #expect(ProjectDrag.groups(of: rows, frames: frames.filter { $0.key != rows[1].id }) == [40 ... 72, 116 ... 148])
        #expect(ProjectDrag.groups(of: rows, frames: frames.filter { $0.key != rows[2].id }).isEmpty)
    }

    // Catches: the Detached row starting a group of its own, which would add a drop slot inside its project
    @Test func theDetachedRowBelongsToTheGroupOfItsProject() {
        let rows: [SidebarRow] = [
            .header(app, isExpanded: true, isBusy: false),
            .detached(app, paths: ["/w/app/d"], isExpanded: false),
            .project(notes, isMissing: false),
        ]
        let frames = [
            rows[0].id: CGRect(x: 0, y: 40, width: 200, height: 32),
            rows[1].id: CGRect(x: 0, y: 72, width: 200, height: 32),
            rows[2].id: CGRect(x: 0, y: 116, width: 200, height: 32),
        ]

        #expect(ProjectDrag.groups(of: rows, frames: frames) == groups)
    }

    @Test(arguments: [(0.0, 0), (60.0, 0), (80.0, 1), (130.0, 1), (140.0, 2), (500.0, 2)])
    func theSlotCountsTheGroupsWhoseMiddleIsAboveThePointer(pointer: Double, slot: Int) {
        #expect(ProjectDrag.slot(at: CGFloat(pointer), in: groups) == slot)
        #expect(ProjectDrag.slot(at: CGFloat(pointer), in: []) == 0)
    }

    @Test(arguments: [
        ([1, 2, 3], 1, 3, 2),
        ([1, 2, 3], 3, 0, 0),
        ([1, 2, 3], 2, 2, 1),
        ([1, 2, 3], 9, 1, 1),
    ])
    func aDropSlotBecomesAnIndexCountedWithoutTheDraggedProject(projects: [Int], dragged: Int, slot: Int, index: Int) {
        let ids = projects.map { ProjectID(rawValue: $0) }

        #expect(ProjectDrag.index(slot: slot, dragging: ProjectID(rawValue: dragged), in: ids) == index)
    }

    @Test(arguments: [(0, 40.0), (1, 110.0), (2, 148.0), (5, 148.0)])
    func theMarkerSitsAboveTheFirstGroupInTheGapBetweenTwoOrBelowTheLast(slot: Int, line: Double) {
        #expect(ProjectDrag.markerY(slot: slot, in: groups) == CGFloat(line))
        #expect(ProjectDrag.markerY(slot: slot, in: []) == nil)
    }
}
