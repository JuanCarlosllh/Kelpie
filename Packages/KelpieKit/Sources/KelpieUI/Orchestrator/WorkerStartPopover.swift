import KelpieCore
import SwiftUI

/// Starts a worker through `worker.handover`. The draft lives in the model, so a popover closed by a click elsewhere keeps it.
struct WorkerStartPopover: View {
    @Bindable var model: WorkspaceModel
    @State private var workflows: [Workflow] = []
    @State private var models = ClaudeModels.aliases
    @State private var problem: String?
    @State private var isStarting = false

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 4) {
                Text("New Worker").font(.title3.weight(.semibold))
                Text("Kelpie starts Claude Code on the prompt in a new worktree, and the orchestrator takes the worker over.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .lineLimit(2, reservesSpace: true)
            }
            Grid(alignment: .leadingFirstTextBaseline, horizontalSpacing: 10, verticalSpacing: 10) {
                GridRow {
                    label("Project")
                    Picker("Project", selection: $model.workerForm.project) {
                        if model.projects.isEmpty { Text("No projects").tag("") }
                        ForEach(model.projects) { Text($0.name).tag($0.folder) }
                    }
                    .labelsHidden()
                    .fixedSize()
                }
                GridRow {
                    label("Name or issue")
                    TextField("Name or issue", text: $model.workerForm.target, prompt: Text("fix-login, ACME-12 or a Jira link")).labelsHidden()
                }
                GridRow {
                    label("Workflow")
                    workflowPicker
                }
                GridRow {
                    label("Model")
                    ModelComboBox(text: $model.workerForm.model, suggestions: models, placeholder: "Your Claude Code default")
                }
                GridRow(alignment: .top) {
                    label("Prompt")
                    TextEditor(text: $model.workerForm.prompt)
                        .font(.body)
                        .scrollContentBackground(.hidden)
                        .padding(4)
                        .frame(height: 120)
                        .background(Color(nsColor: .textBackgroundColor), in: .rect(cornerRadius: 5))
                        .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(.separator))
                        .accessibilityLabel("Prompt")
                }
            }
            footer
        }
        .padding(20)
        .frame(width: 500)
        .disabled(isStarting)
        .onAppear(perform: load)
    }

    private func label(_ text: String) -> some View {
        Text(text).gridColumnAlignment(.trailing)
    }

    private var workflowPicker: some View {
        let running = model.isOrchestratorRunning
        return VStack(alignment: .leading, spacing: 4) {
            Picker("Workflow", selection: running ? $model.workerForm.workflow : .constant(nil)) {
                Text("None").tag(String?.none)
                ForEach(workflows, id: \.name) { Text($0.name).tag(Optional($0.name)) }
            }
            .labelsHidden()
            .fixedSize()
            .disabled(!running || workflows.isEmpty)
            if let note = workflowNote(running: running) {
                Text(note).font(.caption).foregroundStyle(.secondary).lineLimit(3)
            }
        }
    }

    private func workflowNote(running: Bool) -> String? {
        if !running { return "Without a running orchestrator, the worker only runs its prompt. Open the Orchestrator to hand it a workflow." }
        if workflows.isEmpty { return "No workflows yet. Settings > Orchestrator opens their folder." }
        return workflows.first { $0.name == model.workerForm.workflow }?.description
    }

    private var footer: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            if isStarting {
                ProgressView().controlSize(.small)
                Text("Starting…").foregroundStyle(.secondary)
            } else if let problem {
                Text(problem).foregroundStyle(.red).lineLimit(4).textSelection(.enabled)
            } else if let missing = model.workerForm.missing {
                Text(missing).foregroundStyle(.secondary).lineLimit(2)
            }
            Spacer(minLength: 8)
            Button("Cancel") { model.isWorkerFormShown = false }
                .keyboardShortcut(.cancelAction)
            Button("Start", action: start)
                .keyboardShortcut(.defaultAction)
                .disabled(!model.workerForm.canStart || isStarting)
        }
    }

    private func load() {
        workflows = model.workflowsForForm()
        Task { models = await model.modelsForForm() }
        if !model.projects.contains(where: { $0.folder == model.workerForm.project }) { model.workerForm.project = model.projects.first?.folder ?? "" }
    }

    private func start() {
        let arguments = model.workerForm.arguments(orchestratorIsRunning: model.isOrchestratorRunning)
        problem = nil
        isStarting = true
        Task {
            defer { isStarting = false }
            do {
                try await model.handOverWorker(arguments)
                model.workerForm = WorkerStartForm()
                model.isWorkerFormShown = false
            } catch {
                problem = FailureText.of(error, from: .handOverWorker)?.details ?? String(describing: error)
            }
        }
    }
}
