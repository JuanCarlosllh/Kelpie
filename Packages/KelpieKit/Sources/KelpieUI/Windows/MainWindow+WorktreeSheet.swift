import AppKit
import KelpieCore
import SwiftUI

public extension MainWindow {
    func chooseWorktree(in id: ProjectID) {
        guard workspace.project(id) != nil, window.attachedSheet == nil else { return }
        show()
        var form = WorktreeForm(project: id, hasTracker: hasIssueTracker, lastSegment: model.lastWorktreeSegment)
        if !hasIssueTracker { form.trackerIsNotSetUp(IssueError(JiraTasks.searchSetup, settings: "jira")) }
        let search = IssueSearch(tracker: jiraTasks)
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
            search: { await search.search($0) },
            icon: { [weak self] in self?.jiraTasks.icon(at: $0) },
            openSettings: { [weak self] in self?.run(.openSettings, ["section": $0]) },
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
