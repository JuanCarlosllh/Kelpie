import KelpieCore
import SwiftUI

/// Pinned above the workers, it shows the activity that belongs to no worker in the preview.
struct OrchestratorActivityRow: View {
    let model: WorkspaceModel
    @State private var isHovered = false

    var body: some View {
        let unseen = model.unseenOrchestratorActivity
        Button { model.previewOrchestrator() } label: {
            HStack(spacing: 10) {
                Image(systemName: "point.3.connected.trianglepath.dotted")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .frame(width: 26, height: 26)
                    .background(Color.primary.opacity(0.07), in: .rect(cornerRadius: 7, style: .continuous))
                VStack(alignment: .leading, spacing: 1) {
                    Text("Orchestrator").font(.callout.weight(.bold))
                    Text("Activity that belongs to no worker").font(.caption).foregroundStyle(.secondary).lineLimit(1)
                }
                Spacer(minLength: 4)
                if unseen > 0 {
                    Text("\(unseen) new")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 1)
                        .background(Color.accentColor, in: .capsule)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.workerRow(isSelected: model.previewsOrchestrator, isHovered: isHovered), in: .rect(cornerRadius: 8, style: .continuous))
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .help("Show the orchestrator's own activity: clones, launches and workers that left")
        .accessibilityLabel(unseen > 0 ? "Orchestrator activity, \(unseen) new" : "Orchestrator activity")
    }
}
