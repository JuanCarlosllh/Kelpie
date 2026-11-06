import KelpieCore
import SwiftUI

/// Saves the token straight to the Keychain through the model, never through a command.
struct SecretField: View {
    let model: SettingsModel
    @State private var draft = ""

    var body: some View {
        HStack(spacing: 8) {
            SecureField("API token", text: $draft, prompt: Text("Paste an API token"))
                .labelsHidden()
                .frame(width: 200)
                .onSubmit(save)
            Button("Save", action: save)
                .disabled(draft.isEmpty)
            Button("Remove") { Task { await model.removeToken() } }
                .disabled(!model.hasJiraToken)
        }
    }

    private func save() {
        guard !draft.isEmpty else { return }
        let token = draft
        draft = ""
        Task { await model.saveToken(token) }
    }
}

struct SecretCaption: View {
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
    }
}
