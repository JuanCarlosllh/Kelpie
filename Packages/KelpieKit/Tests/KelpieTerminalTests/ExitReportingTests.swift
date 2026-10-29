import Foundation
@testable import KelpieTerminal
import Testing

struct ExitReportingTests {
    private static func runLikeGhostty(_ command: String) throws -> (output: String, status: Int32) {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/bash")
        process.arguments = ["--noprofile", "--norc", "-c", "exec -l \(ExitReporting.wrap(command))"]
        let output = Pipe()
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
        try process.run()
        let data = output.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return (String(bytes: data, encoding: .utf8) ?? "", process.terminationStatus)
    }

    @Test func theRealExitCodeTravelsThroughTheTerminalBecauseLoginHidesIt() throws {
        let run = try Self.runLikeGhostty("sh -c 'exit 3'")

        #expect(run.output.contains("\u{1B}]133;C\u{07}"))
        #expect(run.output.hasSuffix("\u{1B}]133;D;3\u{07}"))
        #expect(run.status == 3)
    }

    @Test func commandsKeepTheirShellQuoting() throws {
        let run = try Self.runLikeGhostty(#"printf '%s|' "a b" 'it'"'"'s'"#)

        #expect(run.output.contains("a b|it's|"))
        #expect(run.status == 0)
    }
}
