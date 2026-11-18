import ArgumentParser
import Foundation
import KelpieControl

/// What the orchestrator's Claude Code hooks run. The orchestrator itself never calls these.
struct Hook: ParsableCommand {
    static let configuration = CommandConfiguration(
        abstract: "Checks that the orchestrator's hooks run.",
        shouldDisplay: false,
        subcommands: [Stop.self],
    )

    struct Stop: ParsableCommand {
        static let configuration = CommandConfiguration(
            abstract: "Holds the end of the orchestrator's turn while no kelpie wait runs, as a Claude Code Stop hook.",
        )

        static let patience: Duration = .milliseconds(1500)
        static let step: Duration = .milliseconds(100)

        @OptionGroup var connection: Connection

        /// A wait started just before the turn ended may still be connecting, so it gets a moment.
        func run() {
            let isActive = StopCheck.isActive(FileHandle.standardInput.readDataToEndOfFile())
            let deadline = ContinuousClock.now + Self.patience
            var result = connection.attempt(.listening, timeout: .seconds(2))
            while StopCheck.reason(isActive: isActive, after: result) != nil, ContinuousClock.now < deadline {
                Thread.sleep(forTimeInterval: 0.1)
                result = connection.attempt(.listening, timeout: .seconds(2))
            }
            guard let reason = StopCheck.reason(isActive: isActive, after: result),
                  let data = try? JSONSerialization.data(withJSONObject: ["decision": "block", "reason": reason])
            else { return }
            FileHandle.standardOutput.write(data + Data("\n".utf8))
        }
    }
}

/// Decides whether the orchestrator's turn may end. Only a held turn's reason is printed, as Claude Code's Stop hook output.
enum StopCheck {
    static func isActive(_ input: Data) -> Bool {
        let object = try? JSONSerialization.jsonObject(with: input) as? [String: Any]
        return object?["stop_hook_active"] as? Bool == true
    }

    static func reason(isActive: Bool, after result: Result<ControlResponse, ControlClientError>) -> String? {
        guard !isActive, case let .success(.listening(isListening, queued)) = result, !isListening else { return nil }
        let queue = queued == 0 ? "" : " \(queued) worker events are queued, and the wait prints them at once."
        return "No kelpie wait runs, so no worker event can wake you.\(queue) Start kelpie wait with the Bash tool's run_in_background now, "
            + "then end your turn."
    }
}
