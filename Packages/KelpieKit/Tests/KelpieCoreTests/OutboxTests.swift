import Foundation
@testable import KelpieCore
import Testing

struct OutboxTests {
    private func users(_ count: Int) -> [ConversationEntry] {
        (0 ..< count).flatMap { [ConversationEntry(id: "u\($0)", item: .user("m\($0)", nil)), .init(id: "r\($0)", item: .reply("r\($0)", nil))] }
    }

    @Test func aSentMessageStaysUntilTheTranscriptGainsAUserMessage() {
        var outbox = Outbox()
        outbox.confirm(by: users(2), in: "s")
        outbox.send("Hand KEL-1 over", queued: false, session: "s")

        outbox.confirm(by: users(2) + [.init(id: "w", item: .reply("still working", nil))], in: "s")
        #expect(outbox.messages.map(\.text) == ["Hand KEL-1 over"])

        outbox.confirm(by: users(3), in: "s")
        #expect(outbox.messages.isEmpty)
    }

    @Test func messagesLeaveOneByOneAsTheTranscriptCatchesUp() {
        var outbox = Outbox()
        outbox.confirm(by: users(1), in: "s")
        outbox.send("first", queued: false, session: "s")
        outbox.send("second", queued: true, session: "s")

        outbox.confirm(by: users(2), in: "s")

        #expect(outbox.messages.map(\.text) == ["second"])
        #expect(outbox.messages.first?.isQueued == true)
    }

    @Test func aNewSessionDropsWhatTheOldOneNeverShowed() {
        var outbox = Outbox()
        outbox.confirm(by: users(4), in: "old")
        outbox.send("lost", queued: false, session: "old")

        outbox.confirm(by: [], in: "new")
        #expect(outbox.messages.isEmpty)

        outbox.send("fresh", queued: false, session: "new")
        outbox.confirm(by: users(1), in: "new")
        #expect(outbox.messages.isEmpty)
    }

    @Test func aMessageTheNewSessionShowsOnItsFirstReadLeaves() {
        var outbox = Outbox()
        outbox.confirm(by: users(4), in: "old")
        outbox.send("hello", queued: false, session: "new")

        outbox.confirm(by: users(1), in: "new")

        #expect(outbox.messages.isEmpty)
    }

    @Test func aShellCommandConfirmsItsMessageSoTheNextOneShowsOnce() {
        var outbox = Outbox()
        outbox.confirm(by: users(1), in: "s")
        outbox.send("!git status", queued: false, session: "s")
        outbox.send("And now?", queued: false, session: "s")

        outbox.confirm(by: users(1) + [.init(id: "b", item: .shell("git status", output: nil, nil))], in: "s")

        #expect(outbox.messages.map(\.text) == ["And now?"])
    }
}
