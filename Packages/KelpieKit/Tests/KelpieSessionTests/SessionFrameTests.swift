import Foundation
import KelpieCore
import KelpieSession
import Testing

struct SessionFrameTests {
    private func raw(type: UInt8, length: UInt32, payload: [UInt8] = []) -> [UInt8] {
        [type] + withUnsafeBytes(of: length.bigEndian, Array.init) + payload
    }

    private func decode(_ bytes: [UInt8]) throws(SessionFrameError) -> [SessionFrame] {
        var decoder = SessionFrameDecoder()
        return try decoder.feed(bytes)
    }

    @Test(arguments: [
        SessionFrame.hello(version: 1, role: .relay, cols: 80, rows: 24),
        .hello(version: 1, role: .control, cols: 65535, rows: 1),
        .input([]),
        .input([0, 1, 255]),
        .resize(cols: 132, rows: 50),
        .output([27, 91, 72]),
        .exited(0),
        .exited(-9),
        .exited(Int32.min),
        .end,
        .hello(version: 1, role: .reporter, cols: 0, rows: 0),
        .report(AgentReport(kind: AgentKind(rawValue: "claude"), agentSession: "abc123", processID: 4242, change: .working)),
        .agent(AgentStatus(
            kind: AgentKind(rawValue: "claude"),
            state: .waiting,
            since: Date(timeIntervalSince1970: 1_800_000_000.5),
            processID: 4242,
            agentSession: "abc123",
        )),
        .agent(AgentStatus(
            kind: AgentKind(rawValue: "claude"),
            state: .running,
            since: Date(timeIntervalSince1970: 1_800_000_000),
            processID: 4242,
            agentSession: "abc123",
            detail: AgentDetail(prompt: "fix it", tool: "Bash", target: "make", toolAt: Date(timeIntervalSince1970: 1_800_000_010)),
            started: Date(timeIntervalSince1970: 1_799_999_000),
        )),
        .report(AgentReport(
            kind: AgentKind(rawValue: "claude"), agentSession: "abc123", processID: 4242, change: .waiting, detail: AgentDetail(question: "Allow?"),
        )),
        .answer(AgentAnswer(
            agentSession: "abc123", since: Date(timeIntervalSince1970: 1_800_000_000.25), reply: AgentReply(keys: [0x31], next: .running),
        )),
        .steer(AgentSteer(agentSession: "abc123", since: Date(timeIntervalSince1970: 1_800_000_000.25), action: .send("next\nstep"))),
        .steer(AgentSteer(agentSession: "abc123", since: Date(timeIntervalSince1970: 1_800_000_000), action: .stop)),
        .agent(nil),
        .foreground("npm"),
        .foreground(nil),
    ])
    func everyFrameRoundTripsThroughEncodedAndFeed(frame: SessionFrame) throws {
        #expect(try decode(frame.encoded) == [frame])
    }

    /// A host started by an older build keeps sending statuses without detail until it ends.
    @Test func aStatusFromAnOlderHostDecodesWithAnEmptyDetail() throws {
        let payload = Array(#"{"agentSession":"abc","kind":"claude","processID":7,"since":1800000000,"state":"done"}"#.utf8)

        let frames = try decode(raw(type: 8, length: UInt32(payload.count), payload: payload))

        #expect(frames == [.agent(AgentStatus(
            kind: AgentKind(rawValue: "claude"), state: .done, since: Date(timeIntervalSince1970: 1_800_000_000), processID: 7, agentSession: "abc",
        ))])
    }

    @Test func theHelloLayoutIsFixedOnTheWire() {
        let frame = SessionFrame.hello(version: 1, role: .control, cols: 0x0102, rows: 0x0304)

        #expect(frame.encoded == [1, 0, 0, 0, 7, 0, 1, 2, 1, 2, 3, 4])
    }

    @Test func aFrameSplitAcrossThreeReadsDecodesOnce() throws {
        let bytes = SessionFrame.output([1, 2, 3, 4, 5]).encoded
        var decoder = SessionFrameDecoder()

        #expect(try decoder.feed(bytes[0 ..< 3]).isEmpty)
        #expect(try decoder.feed(bytes[3 ..< 7]).isEmpty)
        #expect(try decoder.feed(bytes[7...]) == [.output([1, 2, 3, 4, 5])])
    }

    @Test func twoFramesInOneFeedComeBackInOrderAndAnEmptyFeedReturnsNothing() throws {
        var decoder = SessionFrameDecoder()

        #expect(try decoder.feed([UInt8]()).isEmpty)
        #expect(try decoder.feed(SessionFrame.input([9]).encoded + SessionFrame.end.encoded) == [.input([9]), .end])
        #expect(try decoder.feed([UInt8]()).isEmpty)
    }

    @Test func anUnknownTypeIsSkippedWithItsPayloadAndTheNextFrameDecodes() throws {
        let unknown = raw(type: 200, length: 3, payload: [1, 2, 3])

        #expect(try decode(unknown + SessionFrame.exited(7).encoded) == [.exited(7)])
    }

    @Test func aTooLongHeaderFailsBeforeAnyPayloadArrives() {
        let header = raw(type: 2, length: UInt32(SessionFrame.maxPayload + 1))

        #expect(throws: SessionFrameError.tooLong(bytes: 1_048_577)) { try decode(header) }
    }

    @Test func aHeaderOfExactlyTheMaximumIsAccepted() throws {
        let header = raw(type: 2, length: UInt32(SessionFrame.maxPayload))

        #expect(try decode(header).isEmpty)
    }

    @Test func aHelloWithAnotherVersionFails() {
        let hello = raw(type: 1, length: 7, payload: [0, 2, 1, 0, 80, 0, 24])

        #expect(throws: SessionFrameError.version(2)) { try decode(hello) }
    }

    @Test func aHelloWithAnUnknownRoleIsMalformed() {
        let hello = raw(type: 1, length: 7, payload: [0, 1, 9, 0, 80, 0, 24])

        #expect(throws: SessionFrameError.malformed(type: 1)) { try decode(hello) }
    }

    @Test func aResizeWithAThreeBytepayloadIsMalformed() {
        let resize = raw(type: 3, length: 3, payload: [0, 80, 0])

        #expect(throws: SessionFrameError.malformed(type: 3)) { try decode(resize) }
    }

    @Test func manySmallFramesFedOneByteAtATimeAllDecode() throws {
        let bytes = (0 ..< 50).flatMap { SessionFrame.output([UInt8($0)]).encoded }
        var decoder = SessionFrameDecoder()
        var frames: [SessionFrame] = []
        for byte in bytes {
            frames += try decoder.feed([byte])
        }

        #expect(frames == (0 ..< 50).map { .output([UInt8($0)]) })
    }

    @Test func aHostWithNoAgentSendsAnEmptyAgentFrame() {
        #expect(SessionFrame.agent(nil).encoded == [8, 0, 0, 0, 0])
    }

    /// A host from an older build never sends this type, and the app reads its silence as nothing running.
    @Test func aPromptSendsAnEmptyForegroundFrameOfItsOwnType() {
        #expect(SessionFrame.foreground(nil).encoded == [9, 0, 0, 0, 0])
        #expect(SessionFrame.version == 1)
    }

    @Test func aForegroundNameThatIsNotUTF8IsMalformed() {
        #expect(throws: SessionFrameError.malformed(type: 9)) { try decode(raw(type: 9, length: 2, payload: [0xFF, 0xFE])) }
    }

    /// A broken reporter must cost only its own connection, never the host.
    @Test(arguments: [(7, Array("not json".utf8)), (7, []), (7, Array("{}".utf8)), (8, Array("[1]".utf8))] as [(UInt8, [UInt8])])
    func agentFramesWithBadJSONAreMalformed(type: UInt8, payload: [UInt8]) {
        #expect(throws: SessionFrameError.malformed(type: type)) { try decode(raw(type: type, length: UInt32(payload.count), payload: payload)) }
    }
}
