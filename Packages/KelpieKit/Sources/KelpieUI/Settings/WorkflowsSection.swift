import KelpieCore
import SwiftUI

/// The folder of the user's workflows, which only the orchestrator loads.
struct WorkflowsSection: View {
    let model: SettingsModel

    var body: some View {
        Section("Workflows") {
            LabeledContent {
                Button(CommandDescriptor.showWorkflows.title) { model.window?.run(.showWorkflows, [:]) }
            } label: {
                Text("Workflows folder")
                Text("Each workflow is a folder with a SKILL.md that tells the orchestrator how to take a worker through a task.")
            }
        }
    }
}
