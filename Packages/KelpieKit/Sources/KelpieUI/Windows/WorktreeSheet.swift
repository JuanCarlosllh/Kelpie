import AppKit
import KelpieCore
import SwiftUI

enum WorktreeCreation {
    case created(note: String?)
    case failed(String)
}

struct WorktreeSheetActions {
    let lookUp: @MainActor (String) async -> Result<JiraIssueBranch, CommandError>
    let create: @MainActor ([String: String]) async -> WorktreeCreation
    let close: @MainActor (WorktreeForm.Segment) -> Void
    let branches: @MainActor (ProjectID) async -> (branches: [ListedBranch], defaultBase: String?)
    /// Nil when a newer search replaced this one.
    var search: @MainActor (String) async -> Result<[IssueSuggestion], IssueError>? = { _ in nil }
    var icon: @MainActor (URL) -> NSImage? = { _ in nil }
    var openSettings: @MainActor (String) -> Void = { _ in }
    var folders: @MainActor (ProjectID, WorktreeForm.FolderListing) async -> [String] = { _, _ in [] }
    var resize: @MainActor (CGSize) -> Void = { _ in }
}

/// Renders a `WorktreeForm` and feeds it the user's edits; the form decides everything else.
struct WorktreeSheet: View {
    let projects: [Project]
    let actions: WorktreeSheetActions
    @State var form: WorktreeForm
    @State private var showsAdvanced = false

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("New Worktree").font(.headline)
            Form {
                Picker("Project:", selection: $form.project) {
                    ForEach(projects) { Text($0.name).tag($0.id) }
                }
                .fixedSize()
                LabeledContent("Start from:") {
                    WorktreeBaseField(
                        text: form.base, suggestions: form.baseSuggestions, onEdit: { form.editBase($0) }, onSubmit: create, onCancel: close,
                    )
                    .frame(minWidth: 300)
                    .disabled(!form.isStartFromEnabled)
                }
                LabeledContent("Source:") { source }
                advanced
            }
            .formStyle(.columns)
            .disabled(form.isCreating || form.createdNote != nil)
            footer
        }
        .padding(20)
        .frame(width: 460)
        .fixedSize(horizontal: false, vertical: true)
        .onGeometryChange(for: CGSize.self, of: \.size) { actions.resize($0) }
        .frame(maxHeight: .infinity, alignment: .top)
        .background { segmentShortcuts }
        .task(id: form.lookup) { await lookUp() }
        .task(id: form.project) { await loadBranches() }
        .task(id: form.searchQuery) { await search() }
        .task(id: form.folderListing) { await loadFolders() }
    }

    private var source: some View {
        VStack(alignment: .leading, spacing: 10) {
            WorktreeSourcePicker(selection: form.segment) { form.select($0) }
                .fixedSize()
            VStack(alignment: .leading, spacing: 6) {
                WorktreeSourceField(
                    text: form.text,
                    prompt: form.segment.prompt,
                    label: form.segment.title,
                    onEdit: { form.edit($0) },
                    onSubmit: submit,
                    onCancel: cancel,
                    onEndEditing: { form.closeSuggestions() },
                    issueList: issueList,
                    branchList: branchList,
                )
                .frame(minWidth: 300)
                message
            }
        }
    }

    /// A disclosure group only toggles on its chevron, so the whole row is the button.
    private var advancedToggle: some View {
        Button {
            withTransaction(Transaction(animation: nil)) { showsAdvanced.toggle() }
        } label: {
            HStack(spacing: 6) {
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .rotationEffect(.degrees(showsAdvanced ? 90 : 0))
                Text("Advanced")
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Advanced")
        .accessibilityValue(showsAdvanced ? "Expanded" : "Collapsed")
    }

    @ViewBuilder private var advanced: some View {
        advancedToggle
        if showsAdvanced {
            LabeledContent("Branch name:") {
                WorktreeSourceField(
                    text: form.branchName,
                    prompt: form.branchNamePlaceholder,
                    label: "Branch name",
                    onEdit: { form.editBranchName($0) },
                    onSubmit: create,
                    onCancel: close,
                    accepting: WorktreeName.typeable,
                    takesFocus: false,
                )
                .frame(minWidth: 300)
                .disabled(!form.isBranchNameEnabled)
            }
            Picker("Checkout:", selection: Binding(get: { form.checkout }, set: { form.selectCheckout($0) })) {
                ForEach(WorktreeForm.Checkout.allCases, id: \.self) { Text($0.title).tag($0) }
            }
            .fixedSize()
            if form.checkout == .selectedFolders {
                LabeledContent("Folders:") {
                    WorktreeFolderField(
                        folders: form.folders,
                        isListing: form.folderListing != nil,
                        suggest: { form.folderSuggestions(for: $0) },
                        onType: { form.typeFolder($0) },
                        onEdit: { form.editFolders($0) },
                        onSubmit: create,
                        onCancel: close,
                    )
                    .frame(minWidth: 300)
                }
            }
        }
    }

    @ViewBuilder private var message: some View {
        let small = Font.system(size: NSFont.smallSystemFontSize)
        if let created = form.createdNote {
            Text(created).font(small).foregroundStyle(.secondary).textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
        } else if let failure = form.failure {
            Text(failure).font(small).foregroundStyle(.red).textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
        } else {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                if form.isSearching {
                    ProgressView().controlSize(.mini).accessibilityLabel("Searching issues")
                }
                Text(form.note ?? form.segment.help).font(small).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                if let section = form.settingsSection {
                    Button("Open Settings…") { actions.openSettings(section) }.controlSize(.small)
                }
            }
        }
    }

    private var issueList: IssueSuggestionList? {
        guard form.segment == .smart, !form.isCreating else { return nil }
        return IssueSuggestionList(
            suggestions: form.suggestions,
            highlighted: form.highlighted,
            icon: actions.icon,
            onMove: { form.moveHighlight(by: $0) },
            onPick: { form.pick($0) },
        )
    }

    private var branchList: BranchSuggestionList? {
        guard form.segment == .branch, !form.isCreating else { return nil }
        return BranchSuggestionList(
            branches: form.branchSuggestions,
            highlighted: form.highlightedBranch,
            onMove: { form.moveHighlight(by: $0) },
            onPick: { form.pick($0) },
        )
    }

    private var footer: some View {
        HStack(spacing: 8) {
            if form.isCreating {
                ProgressView().controlSize(.small)
                Text("Creating…").foregroundStyle(.secondary)
            }
            Spacer()
            if form.createdNote != nil {
                Button("Done") { actions.close(form.segment) }
                    .keyboardShortcut(.defaultAction)
            } else {
                Button("Cancel", action: close)
                    .keyboardShortcut(.cancelAction)
                    .disabled(form.isCreating)
                Button("Create", action: create)
                    .keyboardShortcut(.defaultAction)
                    .disabled(!form.canCreate)
            }
        }
    }

    private var segmentShortcuts: some View {
        ForEach(Array(WorktreeForm.Segment.allCases.enumerated()), id: \.element) { index, segment in
            Button(segment.title) { form.select(segment) }
                .keyboardShortcut(KeyEquivalent(Character(String(index + 1))), modifiers: .command)
                .disabled(form.isCreating)
                .hidden()
                .accessibilityHidden(true)
        }
    }

    private func lookUp() async {
        guard let text = form.lookup else { return }
        let result = await actions.lookUp(text)
        form.resolve(text, with: result)
    }

    private func search() async {
        guard let query = form.searchQuery, let result = await actions.search(query) else { return }
        form.showSearch(result, for: query)
    }

    /// Return and Escape in the field act on an open suggestion list first.
    private func submit() {
        if !form.pickHighlighted() { create() }
    }

    private func cancel() {
        if !form.dismissSuggestions() { close() }
    }

    private func create() {
        guard form.canCreate else { return }
        let arguments = form.arguments
        form.startCreating()
        Task {
            switch await actions.create(arguments) {
            case let .failed(reason): form.fail(reason)
            case let .created(note?): form.finish(note: note)
            case .created(nil): actions.close(form.segment)
            }
        }
    }

    private func loadBranches() async {
        let project = form.project
        let listing = await actions.branches(project)
        form.load(listing.branches, defaultBase: listing.defaultBase, for: project)
    }

    private func loadFolders() async {
        guard let listing = form.folderListing else { return }
        let project = form.project
        let folders = await actions.folders(project, listing)
        guard project == form.project else { return }
        form.load(folders: folders, for: listing)
    }

    private func close() {
        guard !form.isCreating else { return }
        actions.close(form.segment)
    }
}

private extension WorktreeForm.Checkout {
    var title: String {
        switch self {
        case .full: "Full Checkout"
        case .selectedFolders: "Only Selected Folders"
        }
    }
}

private extension WorktreeForm.Segment {
    var prompt: String {
        switch self {
        case .smart: "ACME-12, words or a Jira link"
        case .branch: "feature/sign-in or origin/feature/sign-in"
        case .name: "fix-login"
        }
    }

    var help: String {
        switch self {
        case .smart: "Type a key or words of a summary, or paste a Jira link, to name the worktree and its branch after the issue."
        case .branch: "Opens a worktree on a branch that exists. A branch only on origin gets a local branch that tracks it."
        case .name: "The branch is the name. The folder is the name in lowercase."
        }
    }
}
