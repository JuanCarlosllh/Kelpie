import Foundation
import KelpieCore

@MainActor
public final class OrchestratorFolder: OrchestratorPreparing {
    public static let environmentKey = "KELPIE_ORCHESTRATOR"
    static let allowedCommands = ["Bash(kelpie)", "Bash(kelpie *)"]
    static let deniedCommands = ["Bash(kelpie *--socket*)"]

    public let folder: String
    public let socket: String
    private let command: String
    private let tools: String
    private let worker: (WorkerAgent) -> String

    public init(folder: String, socket: String, command: String, tools: String = "", worker: @escaping (WorkerAgent) -> String = { _ in "" }) {
        self.folder = folder
        self.socket = socket
        self.command = command
        self.tools = tools
        self.worker = worker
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

    /// Kelpie owns `.claude/settings.json` and rewrites it whole. The user's own settings go in `settings.local.json`.
    public func prepare() throws(OrchestratorError) -> TerminalLaunch {
        let settings: [String: Any] = [
            "permissions": ["allow": Self.allowedCommands, "deny": Self.deniedCommands],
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
        return TerminalLaunch.resuming(command, in: folder).reaching(access)
    }

    public var workflowsFolder: String {
        "\(folder)/workflows"
    }

    /// Kelpie owns the plugin, whose skills are the workflows folder, so a resume with its `--plugin-dir` loads new workflows too.
    public static func workflowsPlugin(in folder: String) -> String {
        "\(folder)/.kelpie/workflows-plugin"
    }

    public func prepareWorkflows() throws(OrchestratorError) -> String {
        let plugin = URL(fileURLWithPath: Self.workflowsPlugin(in: folder))
        let skills = plugin.appending(path: "skills")
        let target = "../../workflows"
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

    /// Each subfolder with a `SKILL.md` is a workflow, in the order of its name.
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
