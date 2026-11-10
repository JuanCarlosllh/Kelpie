import ArgumentParser
import Darwin
@testable import KelpieCLI
import KelpieControl
import KelpieCore
import Testing

struct ExitReasonTests {
    @Test(arguments: [
        (ControlClientError.unreachable(errno: ENOENT), ExitReason.unreachable),
        (.unreachable(errno: ECONNREFUSED), .unreachable),
        (.timeout, .timeout),
        (.closed, .protocolViolation),
        (.protocolViolation("garbage"), .protocolViolation),
    ])
    func clientErrorsMapToDistinctExitCodes(error: ControlClientError, status: ExitReason) {
        #expect(CLIFailure.client(error, socket: "/tmp/k.sock", timeout: 5).status == status)
    }

    @Test(arguments: [
        ControlFailure.unknownCommand(id: "x"),
        .invalidArguments(reason: "r"),
        .commandFailed(reason: "r"),
        .malformedRequest(reason: "r"),
        .noWindow,
        .expired,
        .noTerminal,
        .unknownTerminal(id: TerminalID(rawValue: 2)),
    ])
    func appFailuresExitWithOne(reason: ControlFailure) {
        #expect(CLIFailure.app(reason).status == .appFailure)
        #expect(CLIFailure.app(reason).status.rawValue == 1)
    }

    @Test func exitCodesStayStableForScripts() {
        #expect([ExitReason.ok, .appFailure, .unreachable, .timeout, .protocolViolation, .localIO].map(\.rawValue) == [0, 1, 2, 3, 4, 5])
    }

    @Test func screenshotWriteErrorsAreLocalIO() {
        #expect(CLIFailure.screenshotWrite(path: "/nope/x.png", reason: "No such file").status == .localIO)
    }

    @Test func failuresTellClaudeWhatToDoNext() {
        #expect(CLIFailure.client(.unreachable(errno: ENOENT), socket: "/tmp/k.sock", timeout: 5).message.contains("make run"))
        #expect(CLIFailure.client(.timeout, socket: "/tmp/k.sock", timeout: 5).message.contains("scripts/debug.sh sample"))
        #expect(CLIFailure.app(.unknownCommand(id: "x")).message.contains("kelpie commands"))
        #expect(CLIFailure.app(.noTerminal).message.contains("terminal.new"))
        #expect(CLIFailure.app(.unknownTerminal(id: TerminalID(rawValue: 2))).message.contains("kelpie state"))
    }

    @Test(arguments: ["0", "-3"])
    func textNeedsAPositiveLineCount(lines: String) throws {
        let error = #expect(throws: (any Error).self) {
            try Kelpie.parseAsRoot(["text", "--lines", lines])
        }
        #expect(try Kelpie.exitCode(for: #require(error)).rawValue == 64)
    }

    @Test(arguments: [("a=b", "a", "b"), ("url=http://x?y=1", "url", "http://x?y=1")])
    func argumentPairsSplitOnTheFirstEquals(raw: String, key: String, value: String) throws {
        let pair = try #require(ArgumentPair(argument: raw))
        #expect(pair.key == key)
        #expect(pair.value == value)
    }

    @Test(arguments: ["a", "=b", ""])
    func malformedArgumentPairsAreUsageErrors(raw: String) throws {
        #expect(ArgumentPair(argument: raw) == nil)
        let error = #expect(throws: (any Error).self) {
            try Kelpie.parseAsRoot(["invoke", "window.new", raw])
        }
        #expect(try Kelpie.exitCode(for: #require(error)).rawValue == 64)
    }
}
