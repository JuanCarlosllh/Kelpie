import Foundation
import KelpieCore
import KelpieStore
import Testing

@MainActor
struct OrchestratorFolderTests {
    private let root: URL
    private let folder: String
    private let workflows: String
    private let socket = "/tmp/k-orchestrator.sock"

    init() throws {
        root = try FileManager.default.url(
            for: .itemReplacementDirectory, in: .userDomainMask, appropriateFor: URL(fileURLWithPath: NSTemporaryDirectory()), create: true,
        )
        folder = root.appendingPathComponent("Kelpie/orchestrator").path
        workflows = root.appendingPathComponent("Kelpie/workflows").path
    }

    private func settings() throws -> [String: Any] {
        let data = try Data(contentsOf: URL(fileURLWithPath: folder + "/.claude/settings.json"))
        return try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
    }

    @Test func preparingCreatesTheFolderAndItsClaudeSettings() throws {
        let orchestrator = OrchestratorFolder(folder: folder, workflows: workflows, socket: socket, command: { "'claude' '--plugin-dir' '/p'" })

        _ = try orchestrator.prepare()

        let written = try settings()
        #expect((written["permissions"] as? [String: Any])?["allow"] as? [String] == ["Bash(kelpie)", "Bash(kelpie *)"])
        #expect(((written["sandbox"] as? [String: Any])?["network"] as? [String: Any])?["allowUnixSockets"] as? [String] == [socket])
    }

    /// A compaction can drop the workers, their workflows and the running wait from the context, and only Kelpie still knows them.
    @Test func aCompactionGivesTheOrchestratorItsWorkersBack() throws {
        _ = try OrchestratorFolder(folder: folder, workflows: workflows, socket: socket, command: { "claude" }).prepare()
        let hooks = try #require((settings()["hooks"] as? [String: Any])?["SessionStart"] as? [[String: Any]])
        #expect(hooks.map { $0["matcher"] as? String } == ["compact", "startup|resume"])
        let command = try #require((hooks.first?["hooks"] as? [[String: Any]])?.first?["command"] as? String)

        let tools = root.appendingPathComponent("bin")
        try FileManager.default.createDirectory(at: tools, withIntermediateDirectories: true)
        let kelpie = tools.appendingPathComponent("kelpie")
        try Data("#!/bin/sh\nprintf 'listed[%s]' \"$*\"\n".utf8).write(to: kelpie)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: kelpie.path)
        let shell = Process()
        shell.executableURL = URL(fileURLWithPath: "/bin/sh")
        shell.arguments = ["-c", command]
        shell.environment = ["PATH": "\(tools.path):/usr/bin:/bin"]
        let output = Pipe()
        shell.standardOutput = output
        try shell.run()
        shell.waitUntilExit()
        let printed = try #require(String(bytes: output.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8))

        #expect(shell.terminationStatus == 0)
        #expect(printed.contains("listed[worker list]"))
        #expect(printed.contains("workflows:"))
        #expect(printed.contains("kelpie wait"))
    }

    /// Only a running wait wakes the orchestrator, and the model forgets to start one.
    @Test func everyTurnEndAndSessionStartChecksTheWait() throws {
        _ = try OrchestratorFolder(folder: folder, workflows: workflows, socket: socket, command: { "claude" }).prepare()
        let hooks = try #require(settings()["hooks"] as? [String: Any])

        let stop = try #require(hooks["Stop"] as? [[String: Any]])
        let stopCommand = (stop.first?["hooks"] as? [[String: Any]])?.first?["command"] as? String
        let start = try #require(hooks["SessionStart"] as? [[String: Any]]).first { $0["matcher"] as? String == "startup|resume" }
        let startCommand = (start?["hooks"] as? [[String: Any]])?.first?["command"] as? String

        #expect(stopCommand?.contains("kelpie hook stop") == true)
        #expect(startCommand?.contains("kelpie wait") == true)
        #expect(startCommand?.contains("run_in_background") == true)
    }

    /// Without the sandbox, `kelpie --socket` or `KELPIE_SOCKET` reaches the main socket and grants the orchestrator's own approvals.
    @Test func theSandboxConfinesTheOrchestratorsShellToItsOwnSocketWithNoWayOut() throws {
        _ = try OrchestratorFolder(folder: folder, workflows: workflows, socket: socket, command: { "claude" }).prepare()

        let written = try settings()
        let sandbox = try #require(written["sandbox"] as? [String: Any])
        #expect(sandbox["enabled"] as? Bool == true)
        #expect(sandbox["failIfUnavailable"] as? Bool == true)
        #expect(sandbox["allowUnsandboxedCommands"] as? Bool == false)
        #expect(sandbox["autoAllowBashIfSandboxed"] as? Bool == false)
        #expect(Set(sandbox.keys) == ["enabled", "failIfUnavailable", "allowUnsandboxedCommands", "autoAllowBashIfSandboxed", "network"])
        #expect((sandbox["network"] as? [String: Any])?.keys.sorted() == ["allowUnixSockets"])
        #expect((written["permissions"] as? [String: Any])?["deny"] as? [String] == ["Bash(kelpie *--socket*)"])
    }

    @Test func theLaunchRunsTheCommandInTheFolderAndKeepsTheTabWhenClaudeQuits() throws {
        let orchestrator = OrchestratorFolder(folder: folder, workflows: workflows, socket: socket, command: { "'claude' '--plugin-dir' '/p'" })

        let launch = try orchestrator.prepare()

        #expect(launch == TerminalLaunch.resuming("'claude' '--plugin-dir' '/p'", in: folder).reaching(orchestrator.access))
        #expect(orchestrator.folder == folder)
    }

    /// The user may change the permission setting between two sessions, and the next one must follow it.
    @Test func eachStartRunsTheCommandOfThatMoment() throws {
        var skips = false
        let orchestrator = OrchestratorFolder(
            folder: folder,
            workflows: workflows,
            socket: socket,
            command: { skips ? "'claude' '--dangerously-skip-permissions'" : "'claude'" },
        )

        let first = try orchestrator.prepare()
        skips = true
        let second = try orchestrator.prepare()

        #expect(first == TerminalLaunch.resuming("'claude'", in: folder).reaching(orchestrator.access))
        #expect(second == TerminalLaunch.resuming("'claude' '--dangerously-skip-permissions'", in: folder).reaching(orchestrator.access))
    }

    /// Kelpie owns the file, so a stale socket from another build never survives a launch.
    @Test func preparingAgainReplacesWhatTheFileHeld() throws {
        try FileManager.default.createDirectory(atPath: folder + "/.claude", withIntermediateDirectories: true)
        try Data(#"{"sandbox":{"network":{"allowUnixSockets":["/old.sock"]}},"model":"opus"}"#.utf8)
            .write(to: URL(fileURLWithPath: folder + "/.claude/settings.json"))

        _ = try OrchestratorFolder(folder: folder, workflows: workflows, socket: socket, command: { "claude" }).prepare()

        let written = try settings()
        #expect(((written["sandbox"] as? [String: Any])?["network"] as? [String: Any])?["allowUnixSockets"] as? [String] == [socket])
        #expect(written["model"] == nil)
    }

    /// The start command and the access come from the composition root, so this adapter needs no agent integration.
    @Test func workersStartInTheirWorktreeAndKeepTheTabWhenClaudeQuits() {
        let orchestrator = OrchestratorFolder(
            folder: folder, workflows: workflows, socket: socket, command: { "claude" }, tools: "/K.app/Contents/Helpers",
            worker: { "'claude' '--' '\($0.prompt)'" },
        )

        let launch = orchestrator.workerLaunch(WorkerAgent(prompt: "go", model: nil, mode: nil), in: "/w/app/x")

        #expect(launch == TerminalLaunch.resuming("'claude' '--' 'go'", in: "/w/app/x"))
        #expect(launch.orchestrator == nil)
        #expect(orchestrator.access == OrchestratorAccess(socket: socket, tools: "/K.app/Contents/Helpers"))
    }

    @Test func theOrchestratorItselfReachesItsSocket() throws {
        let orchestrator = OrchestratorFolder(
            folder: folder,
            workflows: workflows,
            socket: socket,
            command: { "claude" },
            tools: "/K.app/Contents/Helpers",
            worker: { _ in "" },
        )

        #expect(try orchestrator.prepare().orchestrator == orchestrator.access)
    }

    @Test func aFolderThatCannotBeCreatedFails() throws {
        let blocker = root.appendingPathComponent("file")
        try Data().write(to: blocker)

        #expect(throws: OrchestratorError.folderNotWritable) {
            try OrchestratorFolder(folder: blocker.path + "/orchestrator", workflows: workflows, socket: socket, command: { "claude" }).prepare()
        }
    }

    @Test func preparingCreatesTheWorkflowsFolderAndThePluginThatLoadsIt() throws {
        let orchestrator = OrchestratorFolder(folder: folder, workflows: workflows, socket: socket, command: { "claude" })

        _ = try orchestrator.prepare()

        let plugin = OrchestratorFolder.workflowsPlugin(in: folder)
        let manifest = try JSONSerialization.jsonObject(with: Data(contentsOf: URL(fileURLWithPath: plugin + "/.claude-plugin/plugin.json"))) as? [String: Any]
        #expect(plugin == folder + "/.kelpie/workflows-plugin")
        #expect(manifest?["name"] as? String == "workflows")
        #expect(orchestrator.workflowsFolder == workflows)
        #expect(try FileManager.default.destinationOfSymbolicLink(atPath: plugin + "/skills") == workflows)
    }

    @Test func workflowsAreListedByFolderWithTheDescriptionOfTheirFrontMatter() throws {
        let orchestrator = OrchestratorFolder(folder: folder, workflows: workflows, socket: socket, command: { "claude" })
        try write("---\ndescription: Plan, work, review.\n---\n", to: "review-loop/SKILL.md")
        try write("---\nname: broken\n", to: "arrange/SKILL.md")
        try write("notes", to: "no-skill/README.md")
        try write("loose", to: "loose.md")

        #expect(try orchestrator.workflows() == [
            Workflow(name: "arrange", description: nil),
            Workflow(name: "review-loop", description: "Plan, work, review."),
        ])
    }

    @Test func listingBeforeAnyStartCreatesTheEmptyFolder() throws {
        let orchestrator = OrchestratorFolder(folder: folder, workflows: workflows, socket: socket, command: { "claude" })

        #expect(try orchestrator.workflows() == [])
        #expect(FileManager.default.fileExists(atPath: workflows))
        #expect(try orchestrator.prepareWorkflows() == workflows)
    }

    @Test func preparingAgainKeepsTheUsersWorkflows() throws {
        let orchestrator = OrchestratorFolder(folder: folder, workflows: workflows, socket: socket, command: { "claude" })
        try write("---\ndescription: d\n---\n", to: "mine/SKILL.md")

        _ = try orchestrator.prepare()
        _ = try orchestrator.prepare()

        #expect(try orchestrator.workflows() == [Workflow(name: "mine", description: "d")])
        #expect(FileManager.default.fileExists(atPath: OrchestratorFolder.workflowsPlugin(in: folder) + "/skills/mine/SKILL.md"))
    }

    private func write(_ text: String, to path: String) throws {
        let url = URL(fileURLWithPath: workflows).appending(path: path)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(text.utf8).write(to: url)
    }

    @Test(arguments: [
        (["KELPIE_ORCHESTRATOR": "/tmp/o"], "/tmp/o"),
        (["KELPIE_ORCHESTRATOR": ""], "/Users/me/Library/Application Support/Kelpie/orchestrator-debug"),
        ([:], "/Users/me/Library/Application Support/Kelpie/orchestrator-debug"),
    ])
    func theFolderComesFromTheEnvironmentOrSitsWithTheOtherFilesOfTheVariant(environment: [String: String], expected: String) {
        #expect(OrchestratorFolder.resolve(environment: environment, home: "/Users/me", variant: "debug") == expected)
    }

    /// A checkout's debug build sets `KELPIE_ORCHESTRATOR` but not this, so every build finds the same workflows.
    @Test(arguments: [
        (["KELPIE_WORKFLOWS": "/tmp/w"], "/tmp/w"),
        (["KELPIE_WORKFLOWS": "", "KELPIE_ORCHESTRATOR": "/tmp/o"], "/Users/me/Library/Application Support/Kelpie/workflows"),
    ])
    func workflowsComeFromTheEnvironmentOrOneFolderSharedByEveryBuild(environment: [String: String], expected: String) {
        #expect(OrchestratorFolder.resolveWorkflows(environment: environment, home: "/Users/me") == expected)
    }

    /// Claude Code reads a file inside its folder with no prompt, so an attached image goes there.
    @Test func anAttachedImageIsSavedInsideTheFolder() throws {
        let orchestrator = OrchestratorFolder(folder: folder, workflows: workflows, socket: socket, command: { "claude" })

        let path = try orchestrator.saveImage(Data([1, 2, 3]), fileExtension: "png")

        #expect(path.hasPrefix(folder + "/images/") && path.hasSuffix(".png"))
        #expect(try Data(contentsOf: URL(fileURLWithPath: path)) == Data([1, 2, 3]))
    }
}
