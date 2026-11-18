import KelpieCore
import Testing

struct WorkerStartFormTests {
    private let filled = WorkerStartForm(project: "/src/crew", target: "fix login", workflow: "plan-work-review", prompt: "Fix it", model: "")

    @Test func theFormSendsTheStartArgumentsWithTheWorkflowWhileTheOrchestratorRuns() {
        #expect(filled.arguments(orchestratorIsRunning: true) == [
            "project": "/src/crew", "name": "fix login", "prompt": "Fix it", "workflow": "plan-work-review",
        ])
    }

    @Test func withoutARunningOrchestratorTheWorkerJustRunsItsPrompt() {
        #expect(filled.arguments(orchestratorIsRunning: false) == ["project": "/src/crew", "name": "fix login", "prompt": "Fix it"])
    }

    @Test(arguments: [
        ("ACME-12", "issue", "ACME-12"),
        (" https://acme.atlassian.net/browse/ACME-12 ", "issue", "https://acme.atlassian.net/browse/ACME-12"),
        ("  fix login  ", "name", "fix login"),
    ])
    func aJiraKeyOrLinkNamesTheIssueAndAnythingElseTheBranch(target: String, key: String, value: String) {
        var form = filled
        form.target = target

        let arguments = form.arguments(orchestratorIsRunning: true)

        #expect(arguments[key] == value)
        #expect(arguments[key == "issue" ? "name" : "issue"] == nil)
    }

    @Test func aModelIsSentOnlyWhenTyped() {
        var form = filled
        form.model = " sonnet "

        #expect(form.arguments(orchestratorIsRunning: true)["model"] == "sonnet")
        #expect(filled.arguments(orchestratorIsRunning: true)["model"] == nil)
    }

    @Test(arguments: [
        WorkerStartForm(project: "", target: "x", workflow: nil, prompt: "p", model: ""),
        WorkerStartForm(project: "/src/crew", target: " ", workflow: nil, prompt: "p", model: ""),
        WorkerStartForm(project: "/src/crew", target: "x", workflow: nil, prompt: "\n ", model: ""),
    ])
    func startWaitsForAProjectANameAndAPrompt(form: WorkerStartForm) {
        #expect(!form.canStart)
    }

    @Test func aFilledFormCanStartWithoutAWorkflowOrModel() {
        #expect(WorkerStartForm(project: "/src/crew", target: "x", workflow: nil, prompt: "p", model: "").canStart)
    }

    /// Start stays dimmed while a field is empty, so the form says which.
    @Test func theMissingNoteNamesEachEmptyField() {
        #expect(filled.missing == nil)
        #expect(WorkerStartForm(project: "/src/crew", target: "fix login").missing == "Write a prompt to start.")
        #expect(WorkerStartForm(project: "/src/crew", prompt: "Fix it").missing == "Write a name or issue to start.")
        #expect(WorkerStartForm(target: " ").missing == "Choose a project, write a name or issue and write a prompt to start.")
    }
}
