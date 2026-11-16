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
}

/// Renders a `WorktreeForm` and feeds it the user's edits; the form decides everything else.
struct WorktreeSheet: View {
    let projects: [Project]
    let actions: WorktreeSheetActions
    @State var form: WorktreeForm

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
                }
                LabeledContent("Source:") { source }
            }
            .formStyle(.columns)
            .disabled(form.isCreating || form.createdNote != nil)
            footer
        }
        .padding(20)
        .frame(width: 460)
        .background { segmentShortcuts }
        .task(id: form.lookup) { await lookUp() }
        .task(id: form.project) { await loadBranches() }
    }

    private var source: some View {
        VStack(alignment: .leading, spacing: 6) {
            Picker("Source", selection: Binding(get: { form.segment }, set: { form.select($0) })) {
                ForEach(WorktreeForm.Segment.allCases, id: \.self) { Text($0.title).tag($0) }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .fixedSize()
            .help("Smart ⌘1, Name ⌘2")
            WorktreeSourceField(
                text: form.text,
                prompt: form.segment.prompt,
                label: form.segment.title,
                onEdit: { form.edit($0) },
                onSubmit: create,
                onCancel: close,
            )
            .frame(minWidth: 300)
            message
        }
    }

    @ViewBuilder private var message: some View {
        let small = Font.system(size: NSFont.smallSystemFontSize)
        if let created = form.createdNote {
            Text(created).font(small).foregroundStyle(.secondary).textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
        } else if let failure = form.failure {
            Text(failure).font(small).foregroundStyle(.red).textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
        } else {
            Text(form.note ?? form.segment.help).font(small).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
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

    private func close() {
        guard !form.isCreating else { return }
        actions.close(form.segment)
    }
}

private extension WorktreeForm.Segment {
    var title: String {
        switch self {
        case .smart: "Smart"
        case .name: "Name"
        }
    }

    var prompt: String {
        switch self {
        case .smart: "ACME-12 or a Jira link"
        case .name: "fix-login"
        }
    }

    var help: String {
        switch self {
        case .smart: "Paste a Jira link or key to name the worktree and its branch after the issue."
        case .name: "The branch is the name. The folder is the name in lowercase."
        }
    }
}
