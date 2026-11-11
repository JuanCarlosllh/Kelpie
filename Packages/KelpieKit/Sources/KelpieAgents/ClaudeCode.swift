import Foundation
import KelpieCore

/// Claude Code loads the bundled plugin from `CLAUDE_CODE_PLUGIN_DIRS`, and its hooks call the report mode.
public struct ClaudeCode: AgentIntegration {
    public static let pluginFolder = "kelpie-claude-plugin"
    static let variable = "CLAUDE_CODE_PLUGIN_DIRS"

    public let kind = AgentKind(rawValue: "claude")

    public init() {}

    /// An earlier Kelpie entry is dropped, so a Kelpie inside a Kelpie terminal does not report twice.
    public func environment(resources: String, inherited: [String: String]) -> [String: String] {
        let kept = (inherited[Self.variable] ?? "").split(separator: ":").map(String.init).filter { !$0.hasSuffix("/" + Self.pluginFolder) }
        return [Self.variable: (kept + ["\(resources)/\(Self.pluginFolder)"]).joined(separator: ":")]
    }

    /// The folder is CLAUDE_PROJECT_DIR, because the hook folder and PWD follow a `cd` in Bash.
    public func report(_ hook: AgentHook) -> AgentReport? {
        guard let process = hook.arguments.first.flatMap(Int32.init), process > 0 else { return nil }
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        guard let event = try? decoder.decode(Hook.self, from: hook.input), !event.sessionId.isEmpty, let change = Self.change(of: event) else {
            return nil
        }
        return AgentReport(
            kind: kind,
            agentSession: event.sessionId,
            processID: process,
            change: change,
            folder: hook.environment["CLAUDE_PROJECT_DIR"].flatMap { $0.isEmpty ? nil : $0 },
            options: hook.agentArguments.flatMap(Self.options(from:)),
            detail: Self.detail(of: event),
            toolUse: event.toolUseId,
        )
    }

    struct Hook: Decodable {
        let hookEventName: String
        let sessionId: String
        var notificationType: String?
        var toolName: String?
        var source: String?
        var prompt: String?
        var message: String?
        var toolInput: ClaudeToolInput?
        var toolUseId: String?
        var reason: String?
    }

    /// The session ID comes from a hook, so it must be a plain ID before it reaches a shell.
    public func resumeCommand(_ agent: SavedAgent) -> String? {
        guard agent.session.wholeMatch(of: /[A-Za-z0-9-]{1,64}/) != nil else { return nil }
        return (["claude"] + agent.options + ["--resume", agent.session]).map(ShellWords.quoted).joined(separator: " ")
    }

    /// Flags of `claude --help` 2.1.322 by the words they take, as Commander reads them, plus the prompt-file flags that help hides.
    static let valued: Set<String> = [
        "--agent", "--agents", "--append-system-prompt", "--append-system-prompt-file", "--autocompact", "--debug-file", "--effort",
        "--environment", "--fallback-model", "--input-format", "--json-schema", "--max-budget-usd", "--model", "--output-format",
        "--permission-mode", "--permission-prompts", "--plugin-dir", "--plugin-url", "--remote-control-session-name-prefix",
        "--session-id", "--setting-sources", "--settings", "--system-prompt", "--system-prompt-file", "--system-prompt-snapshot", "-n",
        "--name",
    ]
    static let listed: Set<String> = [
        "--add-dir", "--allowedTools", "--allowed-tools", "--betas", "--disallowedTools", "--disallowed-tools", "--file", "--mcp-config", "--tools",
    ]
    static let optional: Set<String> = [
        "--cloud", "--from-pr", "--prompt-suggestions", "--remote-control", "--teleport", "-d", "--debug", "-r", "--resume", "-w", "--worktree",
    ]
    static let dropped: Set<String> = [
        "-r", "--resume", "-c", "--continue", "--session-id", "--fork-session", "--from-pr", "--teleport", "--cloud", "-w", "--worktree",
    ]

    /// The flags to repeat on resume, without the session choice and the prompt. Nil for a print run, which is no interactive agent.
    static func options(from argv: [String]) -> [String]? {
        let program = argv.first.map { ($0 as NSString).lastPathComponent } ?? ""
        var words = argv.dropFirst(program.hasPrefix("node") ? 2 : 1)
        var kept: [String] = []
        while let word = words.popFirst(), word != "--" {
            guard word.count > 1, word.hasPrefix("-") else { continue }
            let name = word.split(separator: "=", maxSplits: 1).first.map(String.init) ?? word
            if name == "-p" || name == "--print" { return nil }
            var taken = [word]
            if !word.contains("=") {
                if valued.contains(name), let value = words.popFirst() {
                    taken.append(value)
                } else if listed.contains(name) || optional.contains(name) {
                    while let next = words.first, !next.hasPrefix("-") {
                        taken.append(next)
                        words.removeFirst()
                        if optional.contains(name) { break }
                    }
                }
            }
            if !dropped.contains(name) { kept += taken }
        }
        return kept
    }

    static func change(of hook: Hook) -> AgentChange? {
        switch hook.hookEventName {
        case "SessionStart": hook.source == "compact" ? nil : .idle
        case "UserPromptSubmit": .running
        case "PreToolUse": hook.toolName == "AskUserQuestion" ? .waiting : .working
        case "PostToolUse", "PostToolUseFailure": .working
        case "Notification": ["permission_prompt": .waiting, "elicitation_dialog": .waiting, "idle_prompt": .settled][hook.notificationType ?? ""]
        case "Stop", "StopFailure": .done
        case "SessionEnd": ["clear", "resume"].contains(hook.reason) ? nil : .ended
        default: nil
        }
    }

    static func detail(of hook: Hook) -> AgentDetail? {
        switch hook.hookEventName {
        case "UserPromptSubmit":
            hook.prompt.map { AgentDetail(prompt: $0) }
        case "PreToolUse":
            hook.toolName.map { tool in
                let input = hook.toolInput
                guard tool == "AskUserQuestion" else { return AgentDetail(tool: tool, target: target(of: tool, input), toolUse: hook.toolUseId) }
                let choices = input?.options.flatMap { AgentChoices(kind: .question, labels: $0) }
                return AgentDetail(tool: tool, question: input?.question, choices: choices, toolUse: hook.toolUseId)
            }
        case "Notification" where hook.notificationType == "permission_prompt":
            hook.message.map { AgentDetail(question: $0, choices: AgentChoices(kind: .permission, labels: Self.permissionLabels)) }
        case "Notification" where hook.notificationType == "elicitation_dialog":
            hook.message.map { AgentDetail(question: $0) }
        default:
            nil
        }
    }

    /// One digit picks and confirms an option. Deny ends the turn, and no Stop hook follows it.
    public func reply(to choices: AgentChoices, option: Int) -> AgentReply? {
        guard choices.labels.indices.contains(option - 1), option <= 9 else { return nil }
        let denies = choices.kind == .permission && option == choices.labels.count
        return AgentReply(keys: [UInt8(ascii: "0") + UInt8(option)], next: denies ? .idle : .running)
    }

    /// Claude Code's permission dialog lists Yes, a Yes that also allows the like for the session, and No.
    static let permissionLabels = ["Allow", "Always Allow", "Deny"]

    static func target(of tool: String, _ input: ClaudeToolInput?) -> String? {
        switch tool {
        case "Read", "Edit", "MultiEdit", "Write": input?.filePath
        case "Bash": input?.command
        case "Grep", "Glob": input?.pattern
        case "WebFetch": input?.url
        case "WebSearch": input?.query
        case "Task", "Agent": input?.description
        default: nil
        }
    }
}

/// Tool input has a shape per tool, so a field of another type reads as missing instead of failing the hook.
struct ClaudeToolInput: Decodable {
    var filePath: String?
    var command: String?
    var pattern: String?
    var url: String?
    var query: String?
    var description: String?
    var question: String?
    /// The option labels when the input asks exactly one single-choice question.
    var options: [String]?

    init(from decoder: any Decoder) {
        let fields = try? decoder.container(keyedBy: Keys.self)
        func text(_ key: Keys) -> String? {
            (try? fields?.decodeIfPresent(String.self, forKey: key)) ?? nil
        }
        filePath = text(.filePath)
        command = text(.command)
        pattern = text(.pattern)
        url = text(.url)
        query = text(.query)
        description = text(.description)
        let questions = (try? fields?.decodeIfPresent([Question].self, forKey: .questions)) ?? nil
        question = questions?.first?.question
        if let only = questions?.first, questions?.count == 1, only.multiSelect != true {
            options = only.options?.map(\.label)
        }
    }

    private enum Keys: String, CodingKey {
        case filePath, command, pattern, url, query, description, questions
    }

    private struct Question: Decodable {
        let question: String
        let multiSelect: Bool?
        let options: [Option]?
    }

    private struct Option: Decodable {
        let label: String
    }
}
