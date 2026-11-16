import AppKit
import KelpieCore
import SwiftUI

public extension MainWindow {
    func chooseWorktree(in id: ProjectID) {
        guard workspace.project(id) != nil, window.attachedSheet == nil else { return }
        show()
        let hasIssueTracker = jiraTasks.isConfigured
        var form = WorktreeForm(project: id, hasTracker: hasIssueTracker, lastSegment: model.lastWorktreeSegment)
        if !hasIssueTracker { form.trackerIsNotSetUp(IssueError(JiraTasks.searchSetup, settings: "jira")) }
        let search = IssueSearch(tracker: jiraTasks)
        let projects = workspace.projects.filter { workspace.base(of: $0.id) != nil || $0.id == id }
        let sheet = Self.worktreeSheetWindow(projects: projects, actions: WorktreeSheetActions(
            lookUp: { [weak self] text in
                await self?.lookUpWorktreeIssue(text) ?? .failure(.unknown(CommandDescriptor.createWorktree.id))
            },
            create: { [weak self] arguments in await self?.createWorktreeFromSheet(arguments) ?? .created(note: nil) },
            close: { [weak self] segment in
                self?.model.lastWorktreeSegment = segment
                guard let window = self?.window, let sheet = window.attachedSheet else { return }
                window.endSheet(sheet)
            },
            branches: { [weak self] id in await self?.worktreeBranches(of: id) ?? ([], nil) },
            search: { await search.search($0) },
            icon: { [weak self] in self?.jiraTasks.icon(at: $0) },
            openSettings: { [weak self] in self?.run(.openSettings, ["section": $0]) },
            folders: { [weak self] id, listing in await self?.worktreeFolders(of: id, listing) ?? [] },
        ), form: form)
        window.beginSheet(sheet)
    }
}

extension MainWindow {
    static func worktreeSheetWindow(projects: [Project], actions: WorktreeSheetActions, form: WorktreeForm) -> NSWindow {
        let host = NSHostingController<WorktreeSheet?>(rootView: nil)
        // Size constraints from SwiftUI fight the sheet's opening animation until AppKit throws.
        host.sizingOptions = []
        let sheet = NSWindow(contentViewController: host)
        sheet.title = CommandDescriptor.createWorktree.title
        var actions = actions
        actions.resize = { [weak sheet] in sheet?.fit(contentSize: $0) }
        host.rootView = WorktreeSheet(projects: projects, actions: actions, form: form)
        sheet.setContentSize(host.view.fittingSize)
        return sheet
    }

    private func createWorktreeFromSheet(_ arguments: [String: String]) async -> WorktreeCreation {
        let descriptor = CommandDescriptor.createWorktree
        do {
            guard case let .createdWorktree(created)? = try await registry.run(descriptor.id, arguments: arguments) else { return .created(note: nil) }
            return .created(note: created.note)
        } catch {
            Log.commands.commandFailed(descriptor, from: "the New Worktree sheet", error)
            return .failed(FailureText.of(error, from: descriptor)?.details ?? String(describing: error))
        }
    }

    private func worktreeFolders(of id: ProjectID, _ listing: WorktreeForm.FolderListing) async -> [String] {
        guard let project = workspace.project(id) else { return [] }
        return await (try? worktreeTasks.folders(of: listing.base, under: listing.parent, in: project)) ?? []
    }

    /// Suggestions come from local refs only, so a failure leaves the list empty instead of blocking the sheet.
    private func worktreeBranches(of id: ProjectID) async -> (branches: [ListedBranch], defaultBase: String?) {
        guard let project = workspace.project(id) else { return ([], nil) }
        let branches = try? await worktreeTasks.branches(of: project)
        let base = try? await worktreeTasks.defaultBase(of: project)
        return (branches ?? [], base)
    }
}

private extension NSWindow {
    func fit(contentSize size: CGSize) {
        let target = NSSize(width: size.width.rounded(.up), height: size.height.rounded(.up))
        guard contentRect(forFrameRect: frame).size != target else { return }
        Task { @MainActor [weak self] in
            guard let self else { return }
            var next = frameRect(forContentRect: NSRect(origin: .zero, size: target))
            next.origin = NSPoint(x: frame.minX, y: frame.maxY - next.height)
            setFrame(next, display: true, animate: isVisible)
        }
    }
}
