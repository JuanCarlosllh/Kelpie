import KelpieCore
import SwiftUI

extension Color {
    static let orchestrator = Color(nsColor: .systemIndigo)
}

/// The band across the orchestrator's space that says which mode the user is in.
struct OrchestratorHeaderView: View {
    let model: WorkspaceModel

    private var header: OrchestratorHeader {
        OrchestratorHeader(agent: model.orchestratorAgent, rows: model.workerRows, cap: model.workerCap)
    }

    var body: some View {
        let header = header
        HStack(spacing: 12) {
            Image(systemName: "point.3.connected.trianglepath.dotted")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 26, height: 26)
                .background(Color.orchestrator, in: .rect(cornerRadius: 7, style: .continuous))
                .accessibilityHidden(true)
            Text("Orchestrator").font(.headline).fixedSize()
            state(header)
            Picker("Show", selection: Binding(get: { model.orchestratorView }, set: { model.showOrchestrator($0) })) {
                ForEach(OrchestratorView.allCases, id: \.self) { Text($0.title).tag($0) }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .fixedSize()
            .help("Switch between the conversation and the orchestrator's real terminal")
            Divider().frame(height: 18)
            capacity(header)
            if header.needsYou > 0 {
                Text("\(header.needsYou) \(header.needsYou == 1 ? "needs" : "need") you")
                    .font(.callout.weight(.semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 2)
                    .background(.orange, in: .capsule)
            }
            Spacer(minLength: 8)
            placementMenu
            ViewThatFits(in: .horizontal) {
                actions(labelled: true)
                actions(labelled: false)
            }
        }
        .controlSize(.small)
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .background(Color.orchestrator.opacity(0.16))
        .overlay(alignment: .bottom) { Color.orchestrator.opacity(0.6).frame(height: 1) }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Orchestrator")
    }

    private func state(_ header: OrchestratorHeader) -> some View {
        HStack(spacing: 5) {
            if let agent = header.agent { AgentStateIcon(state: agent, size: 11) }
            Text(header.stateTitle)
        }
        .font(.callout)
        .padding(.horizontal, 8)
        .padding(.vertical, 2)
        .background(Color.orchestrator.opacity(0.22), in: .capsule)
    }

    private func capacity(_ header: OrchestratorHeader) -> some View {
        HStack(spacing: 6) {
            HStack(spacing: 2) {
                ForEach(Array(header.slots.enumerated()), id: \.offset) { _, filled in
                    RoundedRectangle(cornerRadius: 1.5)
                        .fill(filled ? Color.orchestrator : Color.orchestrator.opacity(0.25))
                        .frame(width: 5, height: 13)
                }
            }
            .accessibilityHidden(true)
            Text(header.workersText).font(.callout).fixedSize()
        }
        .help("Change the maximum in Settings > Orchestrator")
    }

    /// A narrow window keeps the symbols and drops the words, so nothing wraps.
    private func actions(labelled: Bool) -> some View {
        HStack(spacing: 8) {
            Button { model.run(.showWorkflows) } label: { Label("Workflows", systemImage: "folder") }
                .help("Show the workflows folder in Finder")
            Button { model.window?.confirmNewOrchestratorSession() } label: { Label("New Session", systemImage: "arrow.counterclockwise") }
                .help("End the orchestrator's conversation and start a fresh one. The workers stay.")
            newWorkerButton
        }
        .labelStyle(LabelVisibility(showsTitle: labelled))
        .fixedSize()
    }

    private var newWorkerButton: some View {
        Button { model.showWorkerForm() } label: {
            Label("New Worker", systemImage: "plus")
        }
        .buttonStyle(.borderedProminent)
        .tint(.orchestrator)
        .help("Start a worker on a prompt and hand it to the orchestrator")
        .popover(isPresented: Bindable(model).isWorkerFormShown, arrowEdge: .bottom) { WorkerStartPopover(model: model) }
    }

    private var placementMenu: some View {
        Menu {
            Picker("Worker List", selection: Binding(get: { model.workerPlacement }, set: { model.placeWorkers($0) })) {
                ForEach(WorkerPlacement.allCases, id: \.self) { option in
                    Label(option.title, systemImage: option.symbol).tag(option)
                }
            }
            .pickerStyle(.inline)
        } label: {
            Image(systemName: model.workerPlacement.symbol)
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .help("Move the worker list below or beside the terminals")
        .accessibilityLabel("Worker list position")
        .accessibilityValue(model.workerPlacement.title)
    }
}

private struct LabelVisibility: LabelStyle {
    let showsTitle: Bool

    func makeBody(configuration: Configuration) -> some View {
        if showsTitle {
            HStack(spacing: 4) {
                configuration.icon
                configuration.title
            }
        } else {
            configuration.icon
        }
    }
}

extension WorkerPlacement {
    var symbol: String {
        switch self {
        case .bottom: "rectangle.bottomthird.inset.filled"
        case .left: "sidebar.left"
        case .right: "sidebar.right"
        }
    }
}
