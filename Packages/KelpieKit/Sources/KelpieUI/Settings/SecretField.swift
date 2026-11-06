import KelpieCore
import SwiftUI

/// Saves the token straight to the Keychain through the model, never through a command.
struct SecretField: View {
    static let width: CGFloat = 220

    let model: SettingsModel
    @State private var draft = ""
    @FocusState private var isFocused: Bool

    var body: some View {
        HStack(spacing: 8) {
            SecureField("API token", text: $draft, prompt: Text(prompt))
                .labelsHidden()
                .textFieldStyle(.roundedBorder)
                .multilineTextAlignment(.leading)
                .frame(width: Self.width)
                .disabled(!model.hasJiraAccount)
                .focused($isFocused)
                .onSubmit(save)
                .onChange(of: isFocused) { if !isFocused { save() } }
                .task(id: draft) {
                    guard !draft.isEmpty else { return }
                    try? await Task.sleep(for: DraftField.pause)
                    if !Task.isCancelled { save() }
                }
            if model.hasJiraToken {
                Button("Remove") { Task { await model.removeToken() } }
            }
        }
    }

    private var prompt: String {
        if !model.hasJiraAccount { return "Set the site and email first" }
        return model.hasJiraToken ? String(repeating: "•", count: 16) : "Paste your API token"
    }

    private func save() {
        guard !draft.isEmpty else { return }
        let token = draft
        draft = ""
        Task { await model.saveToken(token) }
    }
}

struct SecretCaption: View {
    static let tokenPage = URL(string: "https://id.atlassian.com/manage-profile/security/api-tokens")!

    let model: SettingsModel
    let setting: SettingDescriptor

    var body: some View {
        if let problem = model.jiraProblem {
            Text(problem).foregroundStyle(.red)
        } else if model.hasJiraToken {
            Text("Saved in the Keychain").foregroundStyle(.secondary)
        } else if let note = setting.note {
            Text(note).foregroundStyle(.secondary)
        }
        Link("Create an API token", destination: Self.tokenPage)
            .help(Self.tokenPage.absoluteString)
    }
}
