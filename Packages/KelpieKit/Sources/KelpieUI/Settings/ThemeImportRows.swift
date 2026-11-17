import KelpieCore
import SwiftUI

/// The imported VS Code extensions under the editor theme rows, each with Remove, and Add Theme… for a repository URL.
struct ThemeImportRows: View {
    let model: SettingsModel
    @State private var isAdding = false

    var body: some View {
        ForEach(model.importedExtensions, id: \.extensionID) { imported in
            LabeledContent {
                Button("Remove", role: .destructive) { try? model.removeTheme(imported.extensionID) }
                    .disabled(model.isImportingTheme)
            } label: {
                Text(imported.title)
                Text("\(imported.themes.count) \(imported.themes.count == 1 ? "theme" : "themes"), from \(imported.origin)")
            }
        }
        LabeledContent {
            Button("Add Theme…") {
                model.themeProblem = nil
                isAdding = true
            }
            .disabled(model.isImportingTheme)
            .popover(isPresented: $isAdding, arrowEdge: .trailing) { ThemeURLField(model: model, isPresented: $isAdding) }
        } label: {
            Text("VS Code themes")
            if let problem = model.themeProblem, !isAdding {
                Text(problem).foregroundStyle(.red)
            } else {
                Text("From a GitHub repository, or from Open VSX when the repository builds its themes at release.")
            }
        }
    }
}

/// The failure stays in the popover, so the user can correct the URL and try again.
private struct ThemeURLField: View {
    let model: SettingsModel
    @Binding var isPresented: Bool
    @State private var url = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("GitHub repository URL").font(.headline)
            TextField("https://github.com/owner/repo", text: $url)
                .textFieldStyle(.roundedBorder)
                .disabled(model.isImportingTheme)
                .onSubmit(add)
            HStack(alignment: .firstTextBaseline) {
                if model.isImportingTheme {
                    ProgressView().controlSize(.small)
                    Text("Importing…").foregroundStyle(.secondary)
                } else if let problem = model.themeProblem {
                    Text(problem).foregroundStyle(.red).fixedSize(horizontal: false, vertical: true)
                }
                Spacer()
                Button("Cancel") { isPresented = false }
                Button("Add", action: add)
                    .keyboardShortcut(.defaultAction)
                    .disabled(url.trimmingCharacters(in: .whitespaces).isEmpty || model.isImportingTheme)
            }
        }
        .padding(16)
        .frame(width: 400)
    }

    private func add() {
        Task {
            guard await (try? model.addTheme(url)) != nil else { return }
            isPresented = false
        }
    }
}
