import Foundation
@testable import KelpieControl
import KelpieCore
import Testing

struct ForegroundWireTests {
    /// Smoke reads `.foreground` with jq, where a missing key reads as null, the same as a prompt.
    @Test func aTerminalReportsItsForegroundProgramOnlyWhileOneRuns() throws {
        let running = TerminalSnapshot(
            id: TerminalID(rawValue: 1),
            project: nil,
            title: "a",
            workingDirectory: "/",
            exitCode: nil,
            isFocused: false,
            foreground: "sleep",
        )
        let idle = TerminalSnapshot(id: TerminalID(rawValue: 2), project: nil, title: "b", workingDirectory: "/", exitCode: nil, isFocused: false)

        let text = try #require(String(bytes: LineCodec.encode(AppSnapshot(version: "1", windows: [], terminals: [running, idle])), encoding: .utf8))

        #expect(text.contains(#""foreground":"sleep","hasActivity":false,"id":1,"#))
        #expect(text.components(separatedBy: "foreground").count == 2)
    }
}
