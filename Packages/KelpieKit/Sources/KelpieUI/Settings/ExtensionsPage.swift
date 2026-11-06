import KelpieCore
import SwiftUI

/// Each installed extension with the controls of the puzzle menu, which run the same commands.
struct ExtensionsPage: View {
    let model: SettingsModel

    var body: some View {
        Form {
            if model.extensions.isEmpty {
                Text("No extensions are installed.").foregroundStyle(.secondary)
            }
            ForEach(model.extensions, id: \.id) { item in
                Section {
                    Toggle("On", isOn: Binding(get: { item.enabled }, set: { model.setExtension(item.id, enabled: $0) }))
                    if let update = item.update {
                        LabeledContent("Update to \(update.version) asks for \(update.added.joined(separator: ", "))") {
                            Button("Approve") { model.approveUpdate(of: item.id) }
                        }
                    }
                    if !item.errors.isEmpty {
                        Text(verbatim: item.errors.joined(separator: "\n")).foregroundStyle(.secondary)
                    }
                    HStack {
                        Button(CommandDescriptor.openExtensionOptions.title) { model.openOptions(of: item.id) }
                            .disabled(!item.loaded)
                        Spacer()
                        Button(CommandDescriptor.removeExtension.title, role: .destructive) { model.removeExtension(item.id) }
                    }
                } header: {
                    Text(verbatim: "\(item.name) \(item.version)")
                }
            }
            Section {
                HStack {
                    Button(CommandDescriptor.installExtension.title) { model.chooseExtension() }
                    Spacer()
                    Button(CommandDescriptor.updateExtensions.title) { model.checkForUpdates() }
                }
            }
        }
        .formStyle(.grouped)
        .navigationTitle(SettingSection.extensions.title)
    }
}
