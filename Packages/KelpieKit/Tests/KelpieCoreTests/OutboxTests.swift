import Foundation
@testable import KelpieCore
import Testing

struct OutboxTests {
    private let start = Date(timeIntervalSince1970: 1_795_600_000)

    private func time(_ seconds: Double) -> Date {
        start.addingTimeInterval(seconds)
    }

    private func user(_ name: String, at seconds: Double) -> ConversationEntry {
        ConversationEntry(id: name, item: .user(name, time(seconds)))
    }

    /// One user message and its reply every 10 seconds.
    private func users(_ range: Range<Int>) -> [ConversationEntry] {
        range.flatMap { [user("u\($0)", at: Double($0) * 10), .init(id: "r\($0)", item: .reply("r\($0)", time(Double($0) * 10 + 5)))] }
    }

    @Test func aSentMessageStaysUntilTheTranscriptGainsAUserMessage() {
        var outbox = Outbox()
        outbox.confirm(by: users(0 ..< 2), in: "s")
        outbox.send("Hand KEL-1 over", queued: false, session: "s", at: time(30))

        outbox.confirm(by: users(0 ..< 2) + [.init(id: "w", item: .reply("still working", time(31)))], in: "s")
        #expect(outbox.messages.map(\.text) == ["Hand KEL-1 over"])

        outbox.confirm(by: users(0 ..< 2) + [user("Hand KEL-1 over", at: 30.2)], in: "s")
        #expect(outbox.messages.isEmpty)
    }

    @Test func aFollowUpStaysWhileTheTranscriptOnlyShowsTheMessageBeforeIt() {
        var outbox = Outbox()
        outbox.confirm(by: users(0 ..< 1), in: "s")
        outbox.send("first", queued: false, session: "s", at: time(30))
        outbox.send("second", queued: true, session: "s", at: time(31))

        outbox.confirm(by: users(0 ..< 1) + [user("first", at: 30.2)], in: "s")

        #expect(outbox.messages.map(\.text) == ["second"])
        #expect(outbox.messages.first?.isQueued == true)
    }

    @Test func aMessageLeavesWhenTheReadWindowDropsOldMessagesAsItArrives() {
        var outbox = Outbox()
        outbox.confirm(by: users(0 ..< 5), in: "s")
        outbox.send("after a long turn", queued: false, session: "s", at: time(60))

        outbox.confirm(by: users(1 ..< 5) + [user("after a long turn", at: 60.2)], in: "s")
        #expect(outbox.messages.isEmpty)

        outbox.send("after the tab was hidden", queued: false, session: "s", at: time(70))
        outbox.confirm(by: users(4 ..< 5) + [user("after the tab was hidden", at: 70.2)], in: "s")
        #expect(outbox.messages.isEmpty)
    }

    @Test func queuedMessagesThatArriveAsOneLeaveTogether() {
        var outbox = Outbox()
        outbox.confirm(by: users(0 ..< 1), in: "s")
        outbox.send("first", queued: true, session: "s", at: time(30))
        outbox.send("second", queued: true, session: "s", at: time(40))

        outbox.confirm(by: users(0 ..< 1) + [user("first\nsecond", at: 50)], in: "s")

        #expect(outbox.messages.isEmpty)
    }

    @Test func aMessageTheTranscriptNeverRecordsLeavesWithTheNextOne() {
        var outbox = Outbox()
        outbox.confirm(by: users(0 ..< 1), in: "s")
        outbox.send("/usage", queued: false, session: "s", at: time(30))
        outbox.send("And now?", queued: false, session: "s", at: time(40))

        outbox.confirm(by: users(0 ..< 1) + [user("And now?", at: 40.2)], in: "s")

        #expect(outbox.messages.isEmpty)
    }

    @Test func aNewSessionDropsWhatTheOldOneNeverShowed() {
        var outbox = Outbox()
        outbox.confirm(by: users(0 ..< 4), in: "old")
        outbox.send("lost", queued: false, session: "old", at: time(40))

        outbox.confirm(by: [], in: "new")
        #expect(outbox.messages.isEmpty)

        outbox.send("fresh", queued: false, session: "new", at: time(50))
        outbox.confirm(by: [user("fresh", at: 50.2)], in: "new")
        #expect(outbox.messages.isEmpty)
    }

    @Test func aMessageTheNewSessionShowsOnItsFirstReadLeaves() {
        var outbox = Outbox()
        outbox.confirm(by: users(0 ..< 4), in: "old")
        outbox.send("hello", queued: false, session: "new", at: time(40))

        outbox.confirm(by: [user("hello", at: 40.2)], in: "new")

        #expect(outbox.messages.isEmpty)
    }

    @Test func aMessageStaysWhenTheFirstReadOfItsSessionOnlyShowsOlderMessages() {
        var outbox = Outbox()
        outbox.send("hello", queued: false, session: "resumed", at: time(40))

        outbox.confirm(by: users(0 ..< 3), in: "resumed")

        #expect(outbox.messages.map(\.text) == ["hello"])
    }

    @Test func aShellCommandConfirmsItsMessageSoTheNextOneShowsOnce() {
        var outbox = Outbox()
        outbox.confirm(by: users(0 ..< 1), in: "s")
        outbox.send("!git status", queued: false, session: "s", at: time(30))
        outbox.send("And now?", queued: false, session: "s", at: time(31))

        outbox.confirm(by: users(0 ..< 1) + [.init(id: "b", item: .shell("git status", output: nil, time(30.2)))], in: "s")

        #expect(outbox.messages.map(\.text) == ["And now?"])
    }
}
