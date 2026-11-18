import Foundation
@testable import KelpieAgents
import KelpieCore
import Testing

struct ClaudeCodeTests {
    private let claude = ClaudeCode()
    private let resources = "/Applications/Kelpie.app/Contents/Resources"

    /// Hook data as the Claude Code hooks reference shows it, with the common fields an adapter must skip.
    private func hook(_ event: String, _ extra: String = "") -> Data {
        Data("""
        {"session_id":"abc123","transcript_path":"/Users/x/.claude/projects/p/abc123.jsonl","cwd":"/Users/x",\
        "permission_mode":"default","hook_event_name":"\(event)"\(extra.isEmpty ? "" : "," + extra)}
        """.utf8)
    }

    private func report(_ arguments: [String], _ input: Data, environment: [String: String] = [:], argv: [String]? = nil) -> AgentReport? {
        claude.report(AgentHook(arguments: arguments, input: input, environment: environment, agentArguments: argv))
    }

    @Test(arguments: [
        ("SessionStart", #""source":"startup""#, AgentChange.idle),
        ("SessionStart", #""source":"resume""#, .idle),
        ("SessionStart", #""source":"clear""#, .idle),
        ("UserPromptSubmit", #""prompt":"fix the bug""#, .running),
        ("PreToolUse", #""tool_name":"AskUserQuestion","tool_input":{},"tool_use_id":"t1""#, .waiting),
        ("PreToolUse", #""tool_name":"Bash","tool_input":{"command":"make"},"tool_use_id":"t2""#, .working),
        ("PostToolUse", #""tool_name":"Bash","tool_input":{"command":"make"},"tool_response":{"stdout":"ok"}"#, .working),
        ("PostToolUseFailure", #""tool_name":"Bash","error":"exit 1""#, .working),
        ("Notification", #""message":"Claude needs your permission","notification_type":"permission_prompt""#, .waiting),
        ("Notification", #""message":"Claude needs your input","notification_type":"elicitation_dialog""#, .waiting),
        ("Notification", #""message":"Claude is waiting for your input","notification_type":"idle_prompt""#, .settled),
        ("Stop", #""stop_hook_active":false,"last_assistant_message":"Done.""#, .done),
        ("StopFailure", #""error":"rate_limit""#, .done),
        ("SessionEnd", #""reason":"prompt_input_exit""#, .ended),
    ])
    func eachHookMapsToItsChange(event: String, extra: String, change: AgentChange) {
        let report = report(["4242"], hook(event, extra))

        #expect(report?.kind == AgentKind(rawValue: "claude"))
        #expect(report?.agentSession == "abc123")
        #expect(report?.processID == 4242)
        #expect(report?.change == change)
    }

    @Test func aStopCarriesTheTurnsLastMessageAndAFailureNone() {
        let stop = report(["4242"], hook("Stop", #""stop_hook_active":false,"last_assistant_message":"Shall I open the pull request?""#))
        let failure = report(["4242"], hook("StopFailure", #""error":"rate_limit""#))

        #expect(stop?.lastMessage == "Shall I open the pull request?")
        #expect(failure?.lastMessage == nil)
    }

    /// Compaction starts a session in the middle of a turn, /clear and /resume end a session for the next in the same process,
    /// and the dialog events can be answered by other hooks.
    @Test(arguments: [
        ("SessionStart", #""source":"compact""#),
        ("SessionEnd", #""reason":"clear""#),
        ("SessionEnd", #""reason":"resume""#),
        ("Notification", #""notification_type":"auth_success""#),
        ("Notification", ""),
        ("PermissionRequest", #""tool_name":"Bash""#),
        ("Elicitation", ""),
        ("SubagentStop", ""),
        ("SomethingNew", ""),
    ])
    func otherEventsGiveNoReport(event: String, extra: String) {
        #expect(report(["4242"], hook(event, extra)) == nil)
    }

    @Test(arguments: [
        ("UserPromptSubmit", #""prompt":"fix the bug\nin the parser""#, AgentDetail(prompt: "fix the bug")),
        ("PreToolUse", #""tool_name":"Read","tool_input":{"file_path":"/a/b.swift"}"#, AgentDetail(tool: "Read", target: "/a/b.swift")),
        ("PreToolUse", #""tool_name":"Edit","tool_input":{"file_path":"/a/b.swift","old_string":"x"}"#, AgentDetail(tool: "Edit", target: "/a/b.swift")),
        ("PreToolUse", #""tool_name":"Write","tool_input":{"file_path":"/a/c.md","content":"x"}"#, AgentDetail(tool: "Write", target: "/a/c.md")),
        ("PreToolUse", #""tool_name":"Bash","tool_input":{"command":"make test","timeout":5}"#, AgentDetail(tool: "Bash", target: "make test")),
        ("PreToolUse", #""tool_name":"Grep","tool_input":{"pattern":"TODO","path":"."}"#, AgentDetail(tool: "Grep", target: "TODO")),
        ("PreToolUse", #""tool_name":"Glob","tool_input":{"pattern":"**/*.swift"}"#, AgentDetail(tool: "Glob", target: "**/*.swift")),
        ("PreToolUse", #""tool_name":"WebFetch","tool_input":{"url":"https://x.dev","prompt":"y"}"#, AgentDetail(tool: "WebFetch", target: "https://x.dev")),
        ("PreToolUse", #""tool_name":"Task","tool_input":{"description":"Find callers","prompt":"y"}"#, AgentDetail(tool: "Task", target: "Find callers")),
        ("PreToolUse", #""tool_name":"TodoWrite","tool_input":{"todos":[]}"#, AgentDetail(tool: "TodoWrite")),
        ("PreToolUse", #""tool_name":"Bash","tool_input":{"command":42}"#, AgentDetail(tool: "Bash")),
        ("PreToolUse", #""tool_name":"Bash","tool_input":[1]"#, AgentDetail(tool: "Bash")),
        (
            "PreToolUse",
            #""tool_name":"AskUserQuestion","tool_input":{"questions":[{"question":"Which port?","options":[]},{"question":"No"}]}"#,
            AgentDetail(tool: "AskUserQuestion", question: "Which port?"),
        ),
        (
            "Notification",
            #""message":"Allow Bash?","notification_type":"permission_prompt""#,
            AgentDetail(question: "Allow Bash?", choices: AgentChoices(kind: .permission, labels: ["Allow", "Always Allow", "Deny"])),
        ),
        ("Notification", #""message":"Fill the form","notification_type":"elicitation_dialog""#, AgentDetail(question: "Fill the form")),
    ])
    func eachEventCarriesItsDetail(event: String, extra: String, detail: AgentDetail) {
        #expect(report(["4242"], hook(event, extra))?.detail == detail)
    }

    @Test(arguments: [
        ("PostToolUse", #""tool_name":"Bash","tool_input":{"command":"make"}"#),
        ("Notification", #""message":"Claude is waiting for your input","notification_type":"idle_prompt""#),
        ("Stop", ""),
        ("SessionStart", #""source":"startup""#),
    ])
    func otherEventsKeepTheDetail(event: String, extra: String) {
        #expect(report(["4242"], hook(event, extra))?.detail == nil)
    }

    private func askDetail(_ questions: String) -> AgentDetail? {
        report(["4242"], hook("PreToolUse", #""tool_name":"AskUserQuestion","tool_input":{"questions":\#(questions)}"#))?.detail
    }

    /// The board answers with a digit, so only one single-choice question gets buttons.
    @Test func oneSingleChoiceQuestionCarriesItsOptions() {
        let one = #"[{"question":"Colour?","header":"C","multiSelect":false,"options":[{"label":"Red","description":"r"},{"label":"Blue"}]}]"#

        #expect(askDetail(one)?.choices == AgentChoices(kind: .question, labels: ["Red", "Blue"]))
        #expect(askDetail(one)?.question == "Colour?")
    }

    @Test(arguments: [
        #"[{"question":"A?","options":[{"label":"x"}]},{"question":"B?","options":[{"label":"y"}]}]"#,
        #"[{"question":"A?","multiSelect":true,"options":[{"label":"x"},{"label":"y"}]}]"#,
        #"[{"question":"A?","options":[]}]"#,
        #"[{"question":"A?"}]"#,
        "[{\"question\":\"A?\",\"options\":[" + (1 ... 10).map { "{\"label\":\"\($0)\"}" }.joined(separator: ",") + "]}]",
    ])
    func otherQuestionsHaveNoChoices(questions: String) {
        #expect(askDetail(questions)?.question == "A?")
        #expect(askDetail(questions)?.choices == nil)
    }

    /// The spike on Claude Code 2.1.322 showed that one digit picks and confirms, and that Deny ends the turn.
    @Test func aDigitAnswersAndDenyLeavesTheAgentIdle() throws {
        let permission = try #require(AgentChoices(kind: .permission, labels: ClaudeCode.permissionLabels))
        let colours = try #require(AgentChoices(kind: .question, labels: ["Red", "Green", "Blue"]))

        #expect(claude.reply(to: permission, option: 1) == AgentReply(keys: Array("1".utf8), next: .running))
        #expect(claude.reply(to: permission, option: 3) == AgentReply(keys: Array("3".utf8), next: .idle))
        #expect(claude.reply(to: colours, option: 3) == AgentReply(keys: Array("3".utf8), next: .running))
        #expect(claude.reply(to: colours, option: 4) == nil)
        #expect(claude.reply(to: colours, option: 0) == nil)
    }

    @Test func toolEventsCarryTheirToolCall() {
        let started = report(["4242"], hook("PreToolUse", #""tool_name":"Edit","tool_input":{"file_path":"/a"},"tool_use_id":"toolu_1""#))
        let ended = report(["4242"], hook("PostToolUse", #""tool_name":"Edit","tool_use_id":"toolu_1""#))
        let failed = report(["4242"], hook("PostToolUseFailure", #""tool_name":"Edit","tool_use_id":"toolu_1""#))

        #expect(started?.toolUse == "toolu_1")
        #expect(started?.detail?.toolUse == "toolu_1")
        #expect(ended?.toolUse == "toolu_1")
        #expect(failed?.toolUse == "toolu_1")
        #expect(report(["4242"], hook("Stop"))?.toolUse == nil)
    }

    @Test func longTextKeepsItsFirstLineUpToTheLimit() {
        let long = String(repeating: "a", count: 400)

        #expect(AgentDetail.clipped(long)?.count == AgentDetail.limit)
        #expect(AgentDetail.clipped(long)?.hasSuffix("…") == true)
        #expect(AgentDetail.clipped("\n  \n  second line \nthird") == "second line")
        #expect(AgentDetail.clipped(" \n ") == nil)
        #expect(AgentDetail(prompt: long).prompt?.count == AgentDetail.limit)
    }

    @Test(arguments: [[], ["claude"], ["0"], ["-3"]] as [[String]])
    func aMissingOrInvalidProcessGivesNoReport(arguments: [String]) {
        #expect(report(arguments, hook("Stop")) == nil)
    }

    @Test(arguments: ["", "not json", #"{"hook_event_name":"Stop"}"#, #"{"session_id":"","hook_event_name":"Stop"}"#])
    func dataWithoutAnEventAndASessionGivesNoReport(input: String) {
        #expect(report(["4242"], Data(input.utf8)) == nil)
    }

    /// The spike of story 098 showed that the hook folder and PWD follow a cd in Bash, and that CLAUDE_PROJECT_DIR does not.
    @Test func theReportCarriesTheProjectFolderAndTheFlagsToKeep() {
        let full = report(
            ["4242"], hook("Stop"),
            environment: ["CLAUDE_PROJECT_DIR": "/work/app", "PWD": "/work/app/sub"],
            argv: ["claude", "--chrome", "fix it"],
        )
        let bare = report(["4242"], hook("Stop"), environment: ["CLAUDE_PROJECT_DIR": ""])

        #expect(full?.folder == "/work/app")
        #expect(full?.options == ["--chrome"])
        #expect(bare?.folder == nil)
        #expect(bare?.options == nil)
    }

    /// Resume repeats the flags the user chose, and never the prompt or the session they picked at the start.
    @Test(arguments: [
        (["claude", "--chrome", "--dangerously-skip-permissions", "fix it"], ["--chrome", "--dangerously-skip-permissions"]),
        (["claude", "--model", "opus", "-r", "abc", "hi"], ["--model", "opus"]),
        (["claude", "--add-dir", "a", "b", "--chrome"], ["--add-dir", "a", "b", "--chrome"]),
        (["claude", "-c"], []),
        (["claude", "-d", "hooks"], ["-d", "hooks"]),
        (["claude", "--permission-mode=plan", "--", "-x"], ["--permission-mode=plan"]),
        (["claude", "--session-id", "u-1", "--fork-session", "-w", "spike", "--name", "work"], ["--name", "work"]),
        (["claude", "-p", "hi"], nil),
        (["claude", "--model", "sonnet", "--print"], nil),
        (["node", "/x/cli.js", "--chrome"], ["--chrome"]),
        ([], []),
    ] as [([String], [String]?)])
    func theFlagsToKeepDropTheSessionChoiceAndThePrompt(argv: [String], options: [String]?) {
        #expect(ClaudeCode.options(from: argv) == options)
    }

    private func saved(_ session: String, options: [String] = ["--chrome"]) -> SavedAgent {
        SavedAgent(kind: claude.kind, session: session, folder: "/work/app", options: options)
    }

    @Test func theResumeCommandRepeatsTheFlagsThenNamesTheSession() {
        #expect(claude.resumeCommand(saved("abc-123")) == "'claude' '--chrome' '--resume' 'abc-123'")
        #expect(claude.resumeCommand(saved("abc-123", options: ["--append-system-prompt", "it's"]))
            == #"'claude' '--append-system-prompt' 'it'\''s' '--resume' 'abc-123'"#)
    }

    /// The session ID comes from a hook, so anything but a plain ID never reaches a shell command.
    @Test(arguments: ["", "a'b", "a b", "$(rm)", "a;b", String(repeating: "a", count: 65)])
    func aSessionThatIsNoPlainIDIsNotResumed(session: String) {
        #expect(claude.resumeCommand(saved(session)) == nil)
    }

    /// A value flag that the tables miss would turn its value into a dropped prompt. Run with KELPIE_LIVE_CLAUDE=1.
    @Test(.enabled(if: ProcessInfo.processInfo.environment["KELPIE_LIVE_CLAUDE"] == "1"))
    func everyValueFlagOfTheInstalledClaudeIsKnown() throws {
        let help = Process()
        help.executableURL = URL(fileURLWithPath: "/usr/bin/env")
        help.arguments = ["claude", "--help"]
        let output = Pipe()
        help.standardOutput = output
        try help.run()
        let text = try #require(String(bytes: output.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8))
        help.waitUntilExit()
        var checked: [String] = []
        var missing: [String] = []
        for line in text.split(separator: "\n") {
            guard let match = line.firstMatch(of: /^ {2}(?:(-\w), )?(--[\w-]+)(?:, (--[\w-]+))? ([<\[])[^>\]]*?(\.\.\.)?[>\]]/) else { continue }
            let table = match.4 == "[" ? ClaudeCode.optional : match.5 == nil ? ClaudeCode.valued : ClaudeCode.listed
            let names = [match.1, match.2, match.3].compactMap(\.self).map(String.init)
            checked += names
            missing += names.filter { !table.contains($0) }
        }
        #expect(checked.contains("--model") && checked.contains("--add-dir") && checked.contains("--resume"), "parsed: \(checked)")
        #expect(missing.isEmpty, "flags missing from their table: \(missing)")
    }

    @Test(arguments: [
        (String?.none, "/Applications/Kelpie.app/Contents/Resources/kelpie-claude-plugin"),
        ("", "/Applications/Kelpie.app/Contents/Resources/kelpie-claude-plugin"),
        ("/u/one:/u/two", "/u/one:/u/two:/Applications/Kelpie.app/Contents/Resources/kelpie-claude-plugin"),
        ("/u/one:/Old/Kelpie.app/Contents/Resources/kelpie-claude-plugin", "/u/one:/Applications/Kelpie.app/Contents/Resources/kelpie-claude-plugin"),
    ])
    func thePluginFolderJoinsTheFoldersOfTheUser(inherited: String?, expected: String) {
        let environment = claude.environment(resources: resources, inherited: inherited.map { ["CLAUDE_CODE_PLUGIN_DIRS": $0] } ?? [:])

        #expect(environment == ["CLAUDE_CODE_PLUGIN_DIRS": expected])
    }

    @Test func theIntegrationsChangeOnlyTheirOwnVariables() {
        let environment = AgentIntegrations.environment(resources: resources, inherited: ["PATH": "/usr/bin", "CLAUDE_CODE_PLUGIN_DIRS": "/u/one"])

        #expect(environment == [
            "PATH": "/usr/bin",
            "CLAUDE_CODE_PLUGIN_DIRS": "/u/one:/Applications/Kelpie.app/Contents/Resources/kelpie-claude-plugin",
        ])
    }

    @Test func anIntegrationIsFoundByItsKind() {
        #expect(AgentIntegrations.integration(for: "claude")?.kind == AgentKind(rawValue: "claude"))
        #expect(AgentIntegrations.integration(for: "codex") == nil)
    }
}
