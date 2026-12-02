import AppKit
import KelpieCore

public extension MainWindow {
    func startUpdates(_ source: any UpdateSource, installer: any UpdateInstalling, current: SemanticVersion, isAutomatic: @escaping () -> Bool) {
        updates.onChange = { [weak self] in self?.toolbar.showUpdate(self?.updates.staged?.version) }
        updates.start(
            source: source, installer: installer, current: current, isAutomatic: isAutomatic,
            hasUnsavedEdits: { [weak self] in !(self?.editedFiles.isEmpty ?? true) },
        )
    }

    func updatesUnavailable(_ reason: UpdateError) {
        updates.unavailable = reason
    }

    /// Unlike `app.checkForUpdates`, the menu always answers, so the user learns that Kelpie is up to date.
    func checkForUpdatesFromMenu() {
        show()
        Task {
            do {
                let staged = try await updates.check()
                showUpdateAlert(staged)
            } catch {
                present(error, from: .checkForUpdates)
            }
        }
    }
}

extension MainWindow {
    var editedFiles: [String] {
        tabs.all(FileContent.self).map(\.look).filter(\.isEdited).map(\.title)
    }

    func checkForUpdates() async throws {
        try await updates.check()
    }

    func restartToUpdate() throws {
        let edited = editedFiles
        guard edited.isEmpty else {
            throw CommandError.invalidArguments("save or close \(edited.joined(separator: ", ")) first, because a restart loses unsaved edits")
        }
        try updates.restart(inBackground: !NSApp.isActive)
    }

    private func showUpdateAlert(_ staged: StagedUpdate?) {
        let alert = NSAlert()
        if let staged {
            alert.messageText = "Kelpie \(staged.version) is ready"
            alert.informativeText = "Kelpie restarts into it while you are away. Terminals and agents keep running."
            alert.addButton(withTitle: "Restart Now")
            alert.addButton(withTitle: "Later")
        } else {
            alert.messageText = "Kelpie is up to date"
            alert.informativeText = updates.current.map { "Version \($0) is the newest release." } ?? ""
        }
        alert.beginSheetModal(for: window) { [weak self] response in
            guard staged != nil, response == .alertFirstButtonReturn else { return }
            MainActor.assumeIsolated { self?.run(.restartToUpdate) }
        }
    }
}
