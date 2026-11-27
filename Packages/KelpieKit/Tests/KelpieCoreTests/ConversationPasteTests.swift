import Foundation
@testable import KelpieCore
import Testing

/// Claude Code wraps text that arrived as a long paste in a `pasted_content` tag, which is how every long message from Kelpie's input arrives.
struct ConversationPasteTests {
    private let sent = Date(timeIntervalSince1970: 1_795_600_000)

    private func encoded(_ text: String) -> String {
        (try? String(data: JSONEncoder().encode(text), encoding: .utf8)) ?? "\"\""
    }

    private func user(_ text: String, after seconds: Double = 1) -> Data {
        let time = sent.addingTimeInterval(seconds).formatted(.iso8601)
        return Data(#"{"type":"user","timestamp":"\#(time)","message":{"role":"user","content":\#(encoded(text))}}"#.utf8)
    }

    private func queued(_ prompt: String) -> Data {
        Data(#"{"type":"attachment","attachment":{"type":"queued_command","prompt":\#(encoded(prompt))}}"#.utf8)
    }

    private func pasted(_ text: String, id: String = "bcba") -> String {
        "<pasted_content id=\"\(id)\">\n\(text)\n</pasted_content id=\"\(id)\">"
    }

    private func texts(_ lines: [Data]) -> [String] {
        Conversation.entries(from: lines).compactMap { entry in
            if case let .user(text, _) = entry.item { text } else { nil }
        }
    }

    @Test func aMessageThatIsOnlyAPasteIsTheUsers() {
        let log = "12:15:40\tch_consumer\t1196\tSELECT v.siteId AS siteId\n12:15:37\tch_migrations\t4\tSELECT siteId, cveId"

        #expect(texts([user(pasted(log))]) == [log])
    }

    @Test func aPasteInsideTypedTextLosesItsTags() {
        let typed = "The query returns\n\n\(pasted("row 1\nrow 2"))\n\nand stays in sending"

        #expect(texts([user(typed)]) == ["The query returns\n\nrow 1\nrow 2\n\nand stays in sending"])
    }

    @Test func twoPastesInOneMessageBothLoseTheirTags() {
        let typed = "\(pasted("first", id: "a1")) against \(pasted("second", id: "b2"))"

        #expect(texts([user(typed)]) == ["first against second"])
    }

    @Test func aPastedMessageQueuedDuringATurnIsTheUsers() {
        #expect(texts([queued(pasted("Also check KEL-151\nand KEL-152"))]) == ["Also check KEL-151\nand KEL-152"])
    }

    @Test func pastedMarkupStaysTheUsersAndAPastedCommandTagIsNoCommand() {
        #expect(texts([user(pasted("<task-notification>x</task-notification>"))]) == ["<task-notification>x</task-notification>"])
        #expect(texts([user(pasted("<command-name>/clear</command-name>"))]) == ["<command-name>/clear</command-name>"])
    }

    @Test func aHarnessLineIsStillNotTheUsers() {
        #expect(texts([user("<task-notification>x</task-notification>"), user("<system-reminder>x</system-reminder>")]).isEmpty)
    }

    @Test func aSentMessageLeavesTheOutboxWhenItArrivesAsAPaste() {
        var outbox = Outbox()
        outbox.send("row 1\nrow 2", queued: false, session: "s", at: sent)

        outbox.confirm(by: Conversation.entries(from: [user(pasted("row 1\nrow 2"))]), in: "s")

        #expect(outbox.messages.isEmpty)
    }
}
