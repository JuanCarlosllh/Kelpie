import Foundation
@testable import KelpieCore
import Testing

struct ActivityEntryTests {
    private let now = Date(timeIntervalSince1970: 1000)
    private let terminal = TerminalID(rawValue: 7)

    private func entry(_ event: WorkerEvent, lastMessage: String? = nil) -> [String] {
        guard let entry = ActivityEntry.event(event, lastMessage: lastMessage, at: now) else { return [] }
        return [entry.actor.rawValue, entry.line, entry.detail ?? "-"]
    }

    @Test func aLogKeepsOnlyItsNewestEntries() {
        var entries: [ActivityEntry] = []
        for index in 0 ..< ActivityEntry.limit + 5 {
            entries.append(.init(actor: .kelpie, line: "\(index)", at: now), keepingAtMost: ActivityEntry.limit)
        }

        #expect(entries.count == ActivityEntry.limit)
        #expect(entries.first?.line == "5")
        #expect(entries.last?.line == "\(ActivityEntry.limit + 4)")
    }

    @Test func theNewestDayComesFirstWithItsNewestEntryOnTop() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        let morning = Date(timeIntervalSince1970: 1_762_850_000)
        let nextDay = morning.addingTimeInterval(24 * 3600)
        let entries = [
            ActivityEntry(actor: .worker, line: "a", at: morning),
            ActivityEntry(actor: .worker, line: "b", at: morning.addingTimeInterval(12 * 3600)),
            ActivityEntry(actor: .worker, line: "c", at: nextDay),
        ]

        let days = entries.newestFirstByDay(in: calendar)

        #expect(days.map { $0.entries.map(\.line) } == [["c"], ["b", "a"]])
        #expect(days.map(\.start) == [calendar.startOfDay(for: nextDay), calendar.startOfDay(for: morning)])
    }

    @Test func aFinishedTurnKeepsTheFirstLineOfTheLastMessage() {
        #expect(entry(WorkerEvent(.turnFinished, terminal: terminal), lastMessage: "\n  Plan ready.\nMore") == ["worker", "Finished its turn", "Plan ready."])
        #expect(entry(WorkerEvent(.turnFinished, terminal: terminal)) == ["worker", "Finished its turn", "-"])
    }

    @Test func theUsersDecisionsAreTheirs() {
        #expect(entry(WorkerEvent(.approval, terminal: terminal, details: ["decision": "granted", "note": "cap at 3"])) == [
            "you",
            "Granted the approval",
            "cap at 3",
        ])
        #expect(entry(WorkerEvent(.approval, terminal: terminal, details: ["decision": "refused"])) == ["you", "Refused the approval", "-"])
        #expect(entry(WorkerEvent(.handover, terminal: terminal, details: ["workflow": "review"])) == ["you", "Handed it over from New Worker", "review"])
        #expect(entry(WorkerEvent(.clone, terminal: nil, details: ["decision": "granted", "url": "u"])) == ["you", "Allowed the clone of u", "-"])
        #expect(entry(WorkerEvent(.clone, terminal: nil, details: ["decision": "refused", "url": "u"])) == ["you", "Refused the clone of u", "-"])
    }

    @Test func aQuestionAndAMergeSayWhatHappened() {
        #expect(entry(WorkerEvent(.question, terminal: terminal, details: ["options": "3", "wait": "1"])) == ["worker", "Asked a question", "3 options"])
        #expect(entry(WorkerEvent(.merged, terminal: terminal, details: ["number": "42"])) == ["kelpie", "Pull request #42 merged", "-"])
    }

    @Test func aWorkerThatLeavesIsRecordedApartFromItsEvent() {
        #expect(entry(WorkerEvent(.ended, terminal: terminal)).isEmpty)
        #expect(ActivityEntry.left(.stopped, branch: "kel-1", at: now).line == "Stopped the worker on kel-1")
        #expect(ActivityEntry.left(.removed, branch: "kel-1", at: now).actor == .orchestrator)
        #expect(ActivityEntry.left(.ended, branch: "kel-1", at: now).line == "The worker on kel-1 ended")
        #expect(ActivityEntry.left(.ended, branch: "kel-1", at: now).actor == .kelpie)
    }

    @Test func aSentMessageKeepsOnlyItsSlashCommand() {
        #expect(ActivityEntry.sent("/implement with the note", at: now).detail == "/implement")
        #expect(ActivityEntry.sent("please also fix the tests", at: now).detail == nil)
        #expect(ActivityEntry.sent("/review-branch", at: now).line == "Sent a message")
    }

    @Test func theTimeTravelsAsISOText() throws {
        let entry = ActivityEntry(actor: .you, line: "Granted the approval", at: Date(timeIntervalSince1970: 1_762_850_000))
        let data = try JSONEncoder().encode(entry)

        #expect(String(bytes: data, encoding: .utf8)?.contains(#""time":"2025-11-11T08:33:20Z""#) == true)
        #expect(try JSONDecoder().decode(ActivityEntry.self, from: data) == entry)
    }
}
