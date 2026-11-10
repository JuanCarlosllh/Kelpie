import Foundation
import KelpieCore

@MainActor
public final class OrchestratorFolder: OrchestratorPreparing {
    public static let environmentKey = "KELPIE_ORCHESTRATOR"
    static let allowedCommands = ["Bash(kelpie)", "Bash(kelpie *)"]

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
            "permissions": ["allow": Self.allowedCommands],
            "sandbox": ["network": ["allowUnixSockets": [socket].filter { !$0.isEmpty }]],
        ]
        let url = URL(fileURLWithPath: folder).appending(path: ".claude/settings.json")
        do {
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            let data = try JSONSerialization.data(withJSONObject: settings, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes])
            if (try? Data(contentsOf: url)) != data {
                try data.write(to: url, options: .atomic)
            }
        } catch {
            Log.orchestrator.error("orchestrator folder not prepared: \(String(describing: error), privacy: .private)")
            throw .folderNotWritable
        }
        return TerminalLaunch.resuming(command, in: folder).reaching(access)
    }
}
