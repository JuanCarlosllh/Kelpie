import KelpieCore
import SwiftUI

struct FilesHeader: View {
    let model: WorkspaceModel

    var body: some View {
        HStack(spacing: 6) {
            FileFilterField(text: model.fileFilter.query, onChange: model.filterFiles, onDown: model.focusFileList, onLeave: model.focusTerminal)
            RefreshButton(model: model)
            Menu("More", systemImage: "ellipsis.circle") { FilesMenu(model: model) }
                .labelStyle(.iconOnly)
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .fixedSize()
                .help("More")
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
    }
}

/// Turns into a spinner, as Safari's reload button does, but only when a read is slow enough to notice.
private struct RefreshButton: View {
    private static let patience: Duration = .milliseconds(200)

    let model: WorkspaceModel
    @State private var isSlow = false

    var body: some View {
        Button("Refresh", systemImage: "arrow.clockwise") { model.run(.refreshFiles) }
            .labelStyle(.iconOnly)
            .buttonStyle(.borderless)
            .help("Refresh")
            .opacity(isSlow ? 0 : 1)
            .accessibilityHidden(isSlow)
            .overlay {
                if isSlow {
                    ProgressView().controlSize(.small).accessibilityLabel("Reading files")
                }
            }
            .task(id: model.fileFilter.isListing) {
                isSlow = false
                guard model.fileFilter.isListing, await (try? Task.sleep(for: Self.patience)) != nil else { return }
                isSlow = true
            }
    }
}

/// Finder's wording: hidden files, Show in Finder, and Open With as a submenu that stays visible but dimmed when no editor is installed.
private struct FilesMenu: View {
    let model: WorkspaceModel

    var body: some View {
        Toggle("Show Hidden Files", isOn: setting(.showHiddenFiles, model.fileVisibility.showsHidden))
        Toggle("Show Ignored Files", isOn: setting(.showIgnoredFiles, model.fileVisibility.showsIgnored))
        Divider()
        Button(CommandDescriptor.showFilesInFinder.title) { model.run(.showFilesInFinder) }
        Menu(CommandDescriptor.openFilesWith.title) {
            ForEach(model.editors) { installed in
                Button {
                    model.run(.openFilesWith, ["app": installed.id])
                } label: {
                    Label {
                        Text(verbatim: installed.editor.name)
                    } icon: {
                        Image(nsImage: installed.icon)
                    }
                }
            }
        }
        .disabled(model.editors.isEmpty)
    }

    private func setting(_ setting: SettingDescriptor, _ isOn: Bool) -> Binding<Bool> {
        Binding(get: { isOn }, set: { model.run(.setSetting, ["key": setting.key.rawValue, "value": String($0)]) })
    }
}
