import Foundation
import KelpieCore

@MainActor
public final class OrchestratorFolder: OrchestratorPreparing {
    public static let environmentKey = "KELPIE_ORCHESTRATOR"
    public static let workflowsKey = "KELPIE_WORKFLOWS"
    static let allowedCommands = ["Bash(kelpie)", "Bash(kelpie *)"]
    static let deniedCommands = ["Bash(kelpie *--socket*)"]
    static let afterCompaction = [
        "Your context was just compacted, so Kelpie gives you back what the summary may have lost.",
        "Below are the workers you own, as kelpie worker list prints them.",
        "Load the kelpie skill again, and the workflows:<name> skill of each workflow they show, before you send a worker its next step.",
        "Keep exactly one kelpie wait running in the background. If you are not sure that one still runs, start one.",
        "If the summary dropped something the user asked of you, ask the user again rather than guess.",
    ]

    static let atStart = [
        "Kelpie wakes you only through kelpie wait, so keep exactly one running in the background.",
        "Load the kelpie skill, then start kelpie wait with run_in_background on the Bash tool, unless one already runs.",
    ]
    static let stopCommand = "kelpie hook stop 2>/dev/null || true"

    public let folder: String
    public let workflowsFolder: String
    public let socket: String
    private let command: () -> String
    private let tools: String
    private let worker: (WorkerAgent) -> String

    public init(
        folder: String, workflows: String, socket: String, command: @escaping () -> String, tools: String = "",
        worker: @escaping (WorkerAgent) -> String = { _ in "" },
    ) {
        self.folder = folder
        workflowsFolder = workflows
        self.socket = socket
        self.command = command
        self.tools = tools
        self.worker = worker
    }

    /// Claude Code adds what a SessionStart hook prints to the context.
    static var compactionCommand: String {
        let lines = afterCompaction.map { "'\($0)'" }.joined(separator: " ")
        return "printf '%s\\n' \(lines); kelpie worker list || printf '%s\\n' 'Kelpie did not answer, so run kelpie worker list yourself.'"
    }

    static var startCommand: String {
        "printf '%s\\n' \(atStart.map { "'\($0)'" }.joined(separator: " "))"
    }

    public var access: OrchestratorAccess {
        OrchestratorAccess(socket: socket, tools: tools)
    }

    public func workerLaunch(_ agent: WorkerAgent, in folder: String) -> TerminalLaunch {
        TerminalLaunch.resuming(worker(agent), in: folder)
    }

    public static func resolve(environment: [String: String], home: String, variant: String) -> String {
        if let override = environment[environmentKey], !override.isEmpty { return override }
        return "\(home)/Library/Application Support/Kelpie/orchestrator-\(variant)"
    }

    /// One folder for every build and checkout, because workflows are the user's writing, not the state of one app.
    public static func resolveWorkflows(environment: [String: String], home: String) -> String {
        if let override = environment[workflowsKey], !override.isEmpty { return override }
        return "\(home)/Library/Application Support/Kelpie/workflows"
    }

    /// Kelpie owns `.claude/settings.json` and rewrites it whole. The user's own settings go in `settings.local.json`.
    public func prepare() throws(OrchestratorError) -> TerminalLaunch {
        let settings: [String: Any] = [
            "permissions": ["allow": Self.allowedCommands, "deny": Self.deniedCommands],
            "hooks": [
                "SessionStart": [
                    ["matcher": "compact", "hooks": [["type": "command", "command": Self.compactionCommand]]],
                    ["matcher": "startup|resume", "hooks": [["type": "command", "command": Self.startCommand]]],
                ],
                "Stop": [["hooks": [["type": "command", "command": Self.stopCommand]]]],
            ],
            "sandbox": [
                "enabled": true,
                "failIfUnavailable": true,
                "allowUnsandboxedCommands": false,
                "autoAllowBashIfSandboxed": false,
                "network": ["allowUnixSockets": [socket].filter { !$0.isEmpty }],
            ],
        ]
        let url = URL(fileURLWithPath: folder).appending(path: ".claude/settings.json")
        do {
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            let data = try JSONSerialization.data(withJSONObject: settings, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes])
            try Self.write(data, to: url)
        } catch {
            Log.orchestrator.error("orchestrator folder not prepared: \(String(describing: error), privacy: .private)")
            throw .folderNotWritable
        }
        _ = try prepareWorkflows()
        return TerminalLaunch.resuming(command(), in: folder).reaching(access)
    }

    /// Kelpie owns the plugin, whose skills are the workflows folder, so a resume with its `--plugin-dir` loads new workflows too.
    public static func workflowsPlugin(in folder: String) -> String {
        "\(folder)/.kelpie/workflows-plugin"
    }

    public func prepareWorkflows() throws(OrchestratorError) -> String {
        let plugin = URL(fileURLWithPath: Self.workflowsPlugin(in: folder))
        let skills = plugin.appending(path: "skills")
        let target = workflowsFolder
        let manifest = #"{"name":"workflows","description":"The user's workflows for the Kelpie orchestrator, written by Kelpie."}"#
        let files = FileManager.default
        do {
            try files.createDirectory(atPath: workflowsFolder, withIntermediateDirectories: true)
            try files.createDirectory(at: plugin.appending(path: ".claude-plugin"), withIntermediateDirectories: true)
            try Self.write(Data(manifest.utf8), to: plugin.appending(path: ".claude-plugin/plugin.json"))
            if (try? files.destinationOfSymbolicLink(atPath: skills.path)) != target {
                try? files.removeItem(at: skills)
                try files.createSymbolicLink(atPath: skills.path, withDestinationPath: target)
            }
        } catch {
            Log.orchestrator.error("workflows folder not prepared: \(String(describing: error), privacy: .private)")
            throw .folderNotWritable
        }
        return workflowsFolder
    }

    public func saveImage(_ data: Data, fileExtension: String) throws(OrchestratorError) -> String {
        let images = URL(fileURLWithPath: folder).appending(path: "images")
        let file = images.appending(path: "\(UUID().uuidString).\(fileExtension)")
        do {
            try FileManager.default.createDirectory(at: images, withIntermediateDirectories: true)
            Self.pruneImages(in: images, before: Date().addingTimeInterval(-Self.imageLifetime))
            try data.write(to: file, options: .atomic)
        } catch {
            Log.orchestrator.error("attached image not saved: \(String(describing: error), privacy: .private)")
            throw .folderNotWritable
        }
        return file.path
    }

    static let imageLifetime: TimeInterval = 30 * 24 * 3600

    static func pruneImages(in images: URL, before cutoff: Date) {
        let files = (try? FileManager.default.contentsOfDirectory(at: images, includingPropertiesForKeys: [.contentModificationDateKey])) ?? []
        for file in files {
            guard let modified = try? file.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate, modified < cutoff else { continue }
            try? FileManager.default.removeItem(at: file)
        }
    }

    public func workflows() throws(OrchestratorError) -> [Workflow] {
        let root = try URL(fileURLWithPath: prepareWorkflows())
        let names = (try? FileManager.default.contentsOfDirectory(atPath: root.path)) ?? []
        return names.sorted().compactMap { name in
            guard let data = try? Data(contentsOf: root.appending(path: "\(name)/SKILL.md")) else { return nil }
            return Workflow(folder: name, skill: String(bytes: data, encoding: .utf8) ?? "")
        }
    }

    private static func write(_ data: Data, to url: URL) throws {
        if (try? Data(contentsOf: url)) != data {
            try data.write(to: url, options: .atomic)
        }
    }
}
