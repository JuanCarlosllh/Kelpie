import Foundation
import KelpieCore

public enum ControlResponse: Codable, Sendable, Equatable {
    case pong(version: String, pid: Int32, bundlePath: String)
    case state(snapshot: AppSnapshot)
    case commands(descriptors: [CommandDescriptor])
    case invoked(id: CommandID)
    case answered(id: CommandID, output: CommandOutput)
    case screenshot(png: Data)
    case terminalText(text: String, truncated: Bool)
    /// Empty when the app ended the wait, because it quits.
    case events(events: [WorkerEvent])
    case failure(reason: ControlFailure)
}
