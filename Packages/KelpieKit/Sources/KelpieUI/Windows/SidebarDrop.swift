import KelpieCore
import SwiftUI

struct ProjectDrop: DropDelegate {
    let model: WorkspaceModel
    let groups: [ClosedRange<CGFloat>]
    @Binding var marker: Int?

    func validateDrop(info: DropInfo) -> Bool {
        !groups.isEmpty && info.hasItemsConforming(to: [ProjectDrag.type])
    }

    func dropUpdated(info: DropInfo) -> DropProposal? {
        marker = ProjectDrag.slot(at: info.location.y, in: groups)
        return DropProposal(operation: .move)
    }

    func dropExited(info _: DropInfo) {
        marker = nil
    }

    func performDrop(info: DropInfo) -> Bool {
        let slot = ProjectDrag.slot(at: info.location.y, in: groups)
        marker = nil
        guard let provider = info.itemProviders(for: [ProjectDrag.type]).first else { return false }
        _ = provider.loadDataRepresentation(forTypeIdentifier: ProjectDrag.type.identifier) { [model] data, _ in
            Task { @MainActor in model.dropProject(data, slot: slot) }
        }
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
