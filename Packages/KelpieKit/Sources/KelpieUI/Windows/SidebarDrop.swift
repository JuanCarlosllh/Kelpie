import AppKit
import KelpieCore
import SwiftUI

struct ProjectDrop: DropDelegate {
    let model: WorkspaceModel
    let groups: [ClosedRange<CGFloat>]
    @Binding var marker: Int?
    @Binding var hasDropped: Bool

    func validateDrop(info: DropInfo) -> Bool {
        model.projectOrder == .manual && !groups.isEmpty && info.hasItemsConforming(to: [ProjectDrag.type])
    }

    func dropEntered(info _: DropInfo) {
        hasDropped = false
    }

    /// SwiftUI can send one more update after the drop, which would leave the marker behind.
    func dropUpdated(info: DropInfo) -> DropProposal? {
        guard !hasDropped else { return DropProposal(operation: .move) }
        marker = ProjectDrag.slot(at: info.location.y, in: groups)
        return DropProposal(operation: .move)
    }

    func dropExited(info _: DropInfo) {
        marker = nil
    }

    func performDrop(info: DropInfo) -> Bool {
        let slot = ProjectDrag.slot(at: info.location.y, in: groups)
        hasDropped = true
        marker = nil
        // An item provider takes about 330 ms to hand back the payload, and the drag pasteboard answers at once.
        guard model.projectOrder == .manual,
              let project = ProjectDrag.project(in: NSPasteboard(name: .drag).data(forType: ProjectDrag.pasteboardType)) else { return false }
        model.dropProject(project, slot: slot)
        return true
    }
}

struct ProjectDragSource: ViewModifier {
    let project: ProjectID?

    func body(content: Content) -> some View {
        if let project {
            content.onDrag { ProjectDrag(project: project).provider }
        } else {
            content
        }
    }
}

struct ProjectInsertionMarker: View {
    var body: some View {
        Capsule().fill(Color.accentColor).frame(height: 2)
    }
}

/// The context menu shows both items and dims the end, and VoiceOver offers only the moves that do something.
struct MoveProjectButtons: View {
    let project: ProjectID
    let model: WorkspaceModel
    let showsEnds: Bool

    var body: some View {
        button("Move Up", by: -1)
        button("Move Down", by: 1)
    }

    @ViewBuilder
    private func button(_ title: String, by offset: Int) -> some View {
        let canMove = model.projectIndex(moving: project, by: offset) != nil
        if showsEnds || canMove {
            Button(title) { model.moveProject(project, by: offset) }
                .disabled(!canMove)
        }
    }
}
