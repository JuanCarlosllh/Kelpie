import Foundation
@testable import KelpieControl
import KelpieCore
import Testing

struct WireFormatTests {
    private static let snapshot = AppSnapshot(
        version: "0.1 (1)",
        windows: [WindowSnapshot(number: 42, title: "Kelpie", isKey: true, frame: CGRect(x: 10, y: 20, width: 800, height: 600))],
        projects: [Project(id: ProjectID(rawValue: 1), name: "kelpie", folder: "/work/kelpie")],
        selectedProject: ProjectID(rawValue: 1),
        terminals: [TerminalSnapshot(
            id: TerminalID(rawValue: 2),
            project: ProjectID(rawValue: 1),
            title: "zsh",
            workingDirectory: "/tmp",
            exitCode: 3,
            isFocused: true,
        )],
    )

    static let requests: [ControlRequest] = [
        .ping,
        .state,
        .commands,
        .invoke(id: "window.new", arguments: ["focus": "true"]),
        .screenshot(window: nil),
        .screenshot(window: 42),
        .terminalText(terminal: nil, lines: nil),
        .terminalText(terminal: TerminalID(rawValue: 2), lines: 50),
    ]

    static let responses: [ControlResponse] = [
        .pong(version: "0.1 (1)", pid: 123, bundlePath: "/Applications/Kelpie.app"),
        .state(snapshot: snapshot),
        .commands(descriptors: [CommandDescriptor(id: "window.new", title: "New Window")]),
        .invoked(id: "window.new"),
        .screenshot(png: Data([0x89, 0x50, 0x4E, 0x47])),
        .failure(reason: .unknownCommand(id: "nope")),
        .failure(reason: .invalidArguments(reason: "missing focus")),
        .failure(reason: .commandFailed(reason: "boom")),
        .failure(reason: .malformedRequest(reason: "not JSON")),
        .failure(reason: .noWindow),
        .failure(reason: .expired),
        .terminalText(text: "line 1\nline 2", truncated: true),
        .failure(reason: .noTerminal),
        .failure(reason: .unknownTerminal(id: TerminalID(rawValue: 99))),
    ]

    @Test(arguments: requests)
    func everyRequestSurvivesTheWire(_ request: ControlRequest) throws {
        let line = try LineCodec.encode(request)
        #expect(try LineCodec.decode(ControlRequest.self, from: line, maxBytes: LineCodec.maxRequestBytes) == request)
    }

    @Test(arguments: responses)
    func everyResponseSurvivesTheWire(_ response: ControlResponse) throws {
        let line = try LineCodec.encode(response)
        #expect(try LineCodec.decode(ControlResponse.self, from: line, maxBytes: LineCodec.maxResponseBytes) == response)
    }

    @Test func pinnedRequestJSONStillDecodesSoOlderClientsKeepWorking() throws {
        let line = Data(#"{"invoke":{"arguments":{"focus":"true"},"id":"window.new"}}"#.utf8)

        let request = try LineCodec.decode(ControlRequest.self, from: line, maxBytes: LineCodec.maxRequestBytes)

        #expect(request == .invoke(id: "window.new", arguments: ["focus": "true"]))
    }

    @Test func pinnedTerminalTextRequestStillDecodes() throws {
        let line = Data(#"{"terminalText":{"lines":50,"terminal":2}}"#.utf8)

        let request = try LineCodec.decode(ControlRequest.self, from: line, maxBytes: LineCodec.maxRequestBytes)

        #expect(request == .terminalText(terminal: TerminalID(rawValue: 2), lines: 50))
    }

    @Test func responsesEncodeToPinnedJSON() throws {
        let line = try LineCodec.encode(ControlResponse.invoked(id: "window.new"))

        #expect(String(bytes: line, encoding: .utf8) == #"{"invoked":{"id":"window.new"}}"# + "\n")
    }

    @Test func stateEncodesToPinnedJSONSoScriptsCanReadProjectsAndTheScratchpad() throws {
        let snapshot = AppSnapshot(
            version: "1",
            windows: [],
            projects: [Project(id: ProjectID(rawValue: 1), name: "kelpie", folder: "/work/kelpie")],
            selectedProject: nil,
            terminals: [
                TerminalSnapshot(
                    id: TerminalID(rawValue: 2),
                    project: ProjectID(rawValue: 1),
                    title: "zsh",
                    workingDirectory: "/work/kelpie",
                    exitCode: 3,
                    isFocused: false,
                ),
                TerminalSnapshot(id: TerminalID(rawValue: 3), project: nil, title: "sh", workingDirectory: "/", exitCode: nil, isFocused: true),
            ],
        )

        let line = try LineCodec.encode(ControlResponse.state(snapshot: snapshot))

        #expect(String(bytes: line, encoding: .utf8) == #"{"state":{"snapshot":{"projects":[{"folder":"/work/kelpie","id":1,"name":"kelpie"}],"#
            + #""terminals":[{"exitCode":3,"id":2,"isFocused":false,"project":1,"title":"zsh","workingDirectory":"/work/kelpie"},"#
            + #"{"id":3,"isFocused":true,"title":"sh","workingDirectory":"/"}],"version":"1","windows":[]}}}"# + "\n")
    }

    @Test func binaryPayloadsNeverBreakLineFraming() throws {
        let line = try LineCodec.encode(ControlResponse.screenshot(png: Data([0x0A, 0x89, 0x0A, 0x0D])))

        #expect(line.filter { $0 == 0x0A }.count == 1)
        #expect(line.last == 0x0A)
    }

    @Test func oversizedLinesAreRejectedBeforeDecoding() {
        let line = Data(repeating: 0x20, count: LineCodec.maxRequestBytes + 1)

        #expect(throws: LineCodecError.tooLong(bytes: LineCodec.maxRequestBytes + 1)) {
            try LineCodec.decode(ControlRequest.self, from: line, maxBytes: LineCodec.maxRequestBytes)
        }
    }

    @Test func garbageIsReportedAsMalformed() {
        #expect {
            try LineCodec.decode(ControlRequest.self, from: Data("not json\n".utf8), maxBytes: LineCodec.maxRequestBytes)
        } throws: { error in
            if case LineCodecError.malformed = error { true } else { false }
        }
    }
}
