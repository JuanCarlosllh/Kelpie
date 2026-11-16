import AppKit
import KelpieCore
import SwiftUI

public extension MainWindow {
    func chooseWorktree(in id: ProjectID) {
        guard workspace.project(id) != nil, window.attachedSheet == nil else { return }
        show()
        let form = WorktreeForm(project: id, hasTracker: hasIssueTracker, lastSegment: model.lastWorktreeSegment)
        let projects = workspace.projects.filter { workspace.base(of: $0.id) != nil || $0.id == id }
        let host = NSHostingController<WorktreeSheet?>(rootView: nil)
        host.sizingOptions = .preferredContentSize
        let sheet = NSWindow(contentViewController: host)
        sheet.title = CommandDescriptor.createWorktree.title
        host.rootView = WorktreeSheet(projects: projects, actions: WorktreeSheetActions(
            lookUp: { [weak self] text in
                await self?.lookUpWorktreeIssue(text) ?? .failure(.unknown(CommandDescriptor.createWorktree.id))
            },
            create: { [weak self] arguments in await self?.createWorktreeFromSheet(arguments) },
            close: { [weak self, weak sheet] segment in
                self?.model.lastWorktreeSegment = segment
                guard let sheet else { return }
                sheet.sheetParent?.endSheet(sheet)
            },
        ), form: form)
        window.beginSheet(sheet)
    }
}

extension MainWindow {
    private var hasIssueTracker: Bool {
        jiraTasks.account?.keychainAccount != nil && !jiraTasks.lacksToken
    }

    private func createWorktreeFromSheet(_ arguments: [String: String]) async -> String? {
        let descriptor = CommandDescriptor.createWorktree
        do {
            _ = try await registry.run(descriptor.id, arguments: arguments)
            return nil
        } catch {
            Log.commands.commandFailed(descriptor, from: "the New Worktree sheet", error)
            return FailureText.of(error, from: descriptor)?.details ?? String(describing: error)
        }
    }
}
