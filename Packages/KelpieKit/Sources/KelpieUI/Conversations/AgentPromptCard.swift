import KelpieCore
import SwiftUI

/// What an agent waits on, so the user answers it in its conversation or preview instead of in its terminal.
struct AgentPrompt: Equatable {
    enum Asker: Equatable {
        case orchestrator, worker, agent
    }

    let terminal: TerminalID
    let detail: AgentDetail
    let asker: Asker

    var isPermission: Bool {
        detail.choices?.kind == .permission
    }

    var title: String {
        let who = switch asker {
        case .orchestrator: "The Orchestrator"
        case .worker: "The Worker"
        case .agent: "Claude Code"
        }
        return isPermission ? "\(who) Asks for Permission" : "\(who) Asks"
    }
}

/// Buttons answer through `agent.answer`, as the Control Panel does. A prompt that it cannot answer offers the terminal instead.
struct AgentPromptCard: View {
    let prompt: AgentPrompt
    let model: WorkspaceModel
    var showsTitle = true
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        let detail = prompt.detail
        VStack(alignment: .leading, spacing: 8) {
            if showsTitle {
                Text(prompt.title).font(.caption.weight(.bold)).foregroundStyle(.attention)
            }
            if let question = detail.question { Text(question).textSelection(.enabled) }
            if prompt.isPermission, let tool = detail.tool {
                Text([tool, detail.target].compactMap(\.self).joined(separator: " · "))
                    .font(.callout.monospaced())
                    .foregroundStyle(.secondary)
                    .lineLimit(3)
            }
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 6) { buttons }
                VStack(alignment: .leading, spacing: 6) { buttons }
            }
            .controlSize(.small)
        }
        .padding(showsTitle ? 12 : 9)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(nsColor: .controlBackgroundColor), in: .rect(cornerRadius: 10, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(Color.orange.opacity(0.55)))
        .accessibilityElement(children: .contain)
        .accessibilityLabel(String(prompt.title.prefix(1)) + prompt.title.dropFirst().lowercased())
    }

    @ViewBuilder private var buttons: some View {
        let detail = prompt.detail
        if let choices = detail.choices {
            ForEach(Array(choices.labels.enumerated()), id: \.offset) { index, label in
                answer(index, label)
            }
        }
        Button("Open Terminal") { openTerminal() }
            .buttonStyle(detail.choices == nil ? AnyPrimitiveButtonStyle(.borderedProminent) : AnyPrimitiveButtonStyle(.link))
            .tint(detail.choices == nil ? Color.attentionButton : StatusTint.orange.color(
                isDark: colorScheme == .dark,
                increasedContrast: contrast == .increased,
            ))
    }

    private func openTerminal() {
        switch prompt.asker {
        case .orchestrator: model.showOrchestrator(.terminal)
        case .worker: model.previewWorker(prompt.terminal, tab: .terminal)
        case .agent: model.show(.terminal, of: prompt.terminal)
        }
    }

    @ViewBuilder
    private func answer(_ index: Int, _ label: String) -> some View {
        let button = Button {
            model.answerAgent(prompt.terminal, option: index + 1)
        } label: {
            Text(prompt.isPermission ? label : "\(index + 1)  \(label)").lineLimit(1)
        }
        .help("Answer \(label), as key \(index + 1) does in the agent's terminal")
        if index == 0 {
            button.buttonStyle(.borderedProminent).tint(.attentionButton)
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

extension ConversationPlace {
    var asker: AgentPrompt.Asker {
        switch self {
        case .orchestrator: .orchestrator
        case .tab: .agent
        case .preview: .worker
        }
    }
}
