import Foundation
import KelpieCore

public enum ControlResponse: Codable, Sendable, Equatable {
    case pong(version: String, pid: Int32, bundlePath: String)
    case state(snapshot: AppSnapshot)
    case commands(descriptors: [CommandDescriptor])
    case invoked(id: CommandID)
    case screenshot(png: Data)
    case terminalText(text: String, truncated: Bool)
    case failure(reason: ControlFailure)
}
