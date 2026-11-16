@testable import KelpieCore
import Testing

struct WorkerStartRequestTests {
    private let base = ["project": "kelpie", "name": "fix login", "prompt": "Fix the login form"]

    @Test func aWorkerStartsFromAProjectANameAndAPrompt() throws {
        let request = try WorkerStartRequest(arguments: base)

        #expect(request.project == "kelpie")
        #expect(try request.source == .name(WorktreeName("fix login")))
        #expect(request.agent == WorkerAgent(prompt: "Fix the login form", model: nil, mode: nil))
    }

    @Test func anIssueTakesThePlaceOfTheName() throws {
        let request = try WorkerStartRequest(arguments: ["project": "2", "issue": " ACME-12 ", "prompt": "Do it"])

        #expect(request.source == .issue("ACME-12"))
    }

    @Test func theModelAndThePermissionModeAreOptional() throws {
        let request = try WorkerStartRequest(arguments: base.merging(["model": "opus[1m]", "mode": "plan"]) { $1 })

        #expect(request.agent == WorkerAgent(prompt: "Fix the login form", model: "opus[1m]", mode: "plan"))
    }

    @Test func theWorkflowIsRecordedWhenGiven() throws {
        #expect(try WorkerStartRequest(arguments: base).workflow == nil)
        #expect(try WorkerStartRequest(arguments: base.merging(["workflow": " kit "]) { $1 }).workflow == "kit")
        #expect(try WorkerStartRequest(arguments: base.merging(["workflow": " "]) { $1 }).workflow == nil)
    }

    @Test(arguments: [
        (["name": "x", "prompt": "p"], "project is required"),
        (["project": " ", "name": "x", "prompt": "p"], "project is required"),
        (["project": "kelpie", "prompt": "p"], "name or issue is required"),
        (["project": "kelpie", "name": "x", "issue": "ACME-1", "prompt": "p"], "give only one of name and issue"),
        (["project": "kelpie", "name": "x"], "prompt is required"),
        (["project": "kelpie", "name": "x", "prompt": " \n"], "prompt is required"),
        (["project": "kelpie", "name": "x", "prompt": "p", "model": "--dangerously-skip-permissions"], "model must be a model name such as opus or sonnet"),
        (["project": "kelpie", "name": "x", "prompt": "p", "model": "opus sonnet"], "model must be a model name such as opus or sonnet"),
        (["project": "kelpie", "name": "x", "prompt": "p", "mode": "yolo"], "mode must be one of acceptEdits, auto, dontAsk, manual or plan"),
        (["project": "kelpie", "name": "x", "prompt": "p", "terminal": "3"], "unknown argument terminal"),
        (["project": "kelpie", "existing": "review", "prompt": "p"], "unknown argument existing"),
    ])
    func badArgumentsAreRefused(arguments: [String: String], reason: String) {
        #expect(throws: CommandError.invalidArguments(reason)) { try WorkerStartRequest(arguments: arguments) }
    }

    @Test(arguments: [
        ["mode": "bypassPermissions"],
        ["dangerously-skip-permissions": "true"],
        ["allow-dangerously-skip-permissions": "true"],
        ["env.CLAUDE_DANGEROUSLY_SKIP": "1"],
    ])
    func anythingThatSkipsPermissionsIsRefused(extra: [String: String]) {
        #expect(throws: CommandError.invalidArguments(WorkerStartRequest.skipsPermissions)) {
            try WorkerStartRequest(arguments: base.merging(extra) { $1 })
        }
    }
}
