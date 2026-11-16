import KelpieCore
import SwiftUI

/// What the orchestrator waits on, so the user answers it in the conversation instead of its terminal.
struct OrchestratorPrompt: Equatable {
    let terminal: TerminalID
    let detail: AgentDetail

    var isPermission: Bool {
        detail.choices?.kind == .permission
    }
}

/// Buttons answer through `agent.answer`, as the Control Panel does. A prompt that it cannot answer offers the terminal instead.
struct OrchestratorPromptCard: View {
    let prompt: OrchestratorPrompt
    let model: WorkspaceModel

    var body: some View {
        let detail = prompt.detail
        VStack(alignment: .leading, spacing: 8) {
            Text(prompt.isPermission ? "THE ORCHESTRATOR ASKS FOR PERMISSION" : "THE ORCHESTRATOR ASKS")
                .font(.caption.weight(.bold))
                .foregroundStyle(.orange)
            if let question = detail.question { Text(question).textSelection(.enabled) }
            if prompt.isPermission, let tool = detail.tool {
                Text([tool, detail.target].compactMap(\.self).joined(separator: " · "))
                    .font(.callout.monospaced())
                    .foregroundStyle(.secondary)
                    .lineLimit(3)
            }
            HStack(spacing: 6) {
                if let choices = detail.choices {
                    ForEach(Array(choices.labels.enumerated()), id: \.offset) { index, label in
                        answer(index, label, isDeny: choices.kind == .permission && index == choices.labels.count - 1)
                    }
                }
                Button("Open Terminal") { model.showOrchestrator(.terminal) }
                    .buttonStyle(detail.choices == nil ? AnyPrimitiveButtonStyle(.borderedProminent) : AnyPrimitiveButtonStyle(.link))
                    .tint(.orange)
            }
            .controlSize(.small)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.orange.opacity(0.12), in: .rect(cornerRadius: 10, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(Color.orange.opacity(0.5)))
        .accessibilityElement(children: .contain)
        .accessibilityLabel(prompt.isPermission ? "The orchestrator asks for permission" : "The orchestrator asks")
    }

    @ViewBuilder
    private func answer(_ index: Int, _ label: String, isDeny: Bool) -> some View {
        let button = Button(role: isDeny ? .destructive : nil) {
            model.answerAgent(prompt.terminal, option: index + 1)
        } label: {
            Text(prompt.isPermission ? label : "\(index + 1)  \(label)").lineLimit(1)
        }
        .help("Answer \(label), as key \(index + 1) does in the orchestrator's terminal")
        if index == 0 {
            button.buttonStyle(.borderedProminent).tint(.orange)
        } else {
            button.buttonStyle(.bordered)
        }
    }
}

private struct AnyPrimitiveButtonStyle: PrimitiveButtonStyle {
    private let make: (Configuration) -> AnyView

    init(_ style: some PrimitiveButtonStyle) {
        make = { AnyView(style.makeBody(configuration: $0)) }
    }

    func makeBody(configuration: Configuration) -> some View {
        make(configuration)
    }
}
