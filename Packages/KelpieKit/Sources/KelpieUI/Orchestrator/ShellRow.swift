import AppKit
import KelpieCore
import SwiftUI

/// A `!` command the user ran in the orchestrator's shell, on the user's side, with its output folded below it.
struct ShellRow: View {
    private static let shownCharacters = 20000
    private static let silent = "(Bash completed with no output)"

    let command: String
    let output: String?
    @State private var isExpanded = false

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Spacer(minLength: 60)
                ShellBubble(command: command)
            }
            if let output, !output.isEmpty, output != Self.silent {
                DisclosureGroup(isExpanded: $isExpanded) {
                    Text(output.count > Self.shownCharacters ? output.prefix(Self.shownCharacters) + "\n…" : output)
                        .font(.caption.monospaced())
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(8)
                        .background(Color.primary.opacity(0.05), in: .rect(cornerRadius: 6, style: .continuous))
                } label: {
                    Text(Self.summary(of: output)).font(.caption).foregroundStyle(.secondary)
                }
            } else {
                Text(output == nil ? "Running in the orchestrator's shell" : "No output")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .trailing)
            }
        }
        .contextMenu {
            Button("Copy Command") { Self.copy(command) }
            if let output { Button("Copy Output") { Self.copy(output) } }
        }
    }

    static func summary(of output: String) -> String {
        let lines = output.split(whereSeparator: \.isNewline).count
        return lines == 1 ? "Output · 1 line" : "Output · \(lines) lines"
    }

    private static func copy(_ text: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
    }
}

/// Orange like the input that holds a `!` draft, so a shell command never reads as a message to the orchestrator.
struct ShellBubble: View {
    let command: String

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Text("!").fontWeight(.bold).foregroundStyle(.orange)
            Text(command).textSelection(.enabled)
        }
        .font(.callout.monospaced())
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(Color.orange.opacity(0.14), in: UnevenRoundedRectangle(
            topLeadingRadius: 12, bottomLeadingRadius: 12, bottomTrailingRadius: 4, topTrailingRadius: 12, style: .continuous,
        ))
        .overlay(UnevenRoundedRectangle(
            topLeadingRadius: 12, bottomLeadingRadius: 12, bottomTrailingRadius: 4, topTrailingRadius: 12, style: .continuous,
        ).strokeBorder(Color.orange.opacity(0.6)))
        .accessibilityElement(children: .combine)
        .accessibilityLabel("You ran in the shell: \(command)")
    }
}
