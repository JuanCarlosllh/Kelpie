import Foundation
@testable import KelpieCore
import Testing

struct GitHubItemRefreshTests {
    private let now = ContinuousClock.now
    private let first = GitHubNumber(owner: "acme", repository: "kelpie", number: 412)
    private let second = GitHubNumber(owner: "acme", repository: "kelpie", number: 7)

    private func item(_ title: String) -> GitHubItem {
        GitHubItem(kind: .pullRequest, title: title, state: .open, author: "alice", updated: nil, checks: .passed)
    }

    @Test("unread items are due, so a link that shows is looked up at once")
    func unreadItemsAreDue() {
        #expect(Set(GitHubItemRefresh().due([first, second], now: now)) == [first, second])
    }

    @Test("a fresh item is not due until ten minutes pass, so GitHub is not asked on every poll")
    func ageDecidesDueness() {
        var refresh = GitHubItemRefresh()
        refresh.apply([first: item("A")], asked: [first], at: now)

        #expect(refresh.due([first], now: now + .seconds(599)).isEmpty)
        #expect(refresh.due([first], now: now + .seconds(600)) == [first])
    }

    @Test("an item GitHub did not return counts as read, so a private one is not asked again on every poll")
    func absentItemsCountAsRead() {
        var refresh = GitHubItemRefresh()
        refresh.apply([first: item("A")], asked: [first, second], at: now)

        #expect(refresh.due([first, second], now: now + .seconds(10)).isEmpty)
        #expect(refresh.items[first]?.title == "A")
        #expect(refresh.items[second] == nil)
    }

    @Test("a failure waits two minutes, then twice as long after each further failure, and a success ends the wait")
    func failuresBackOff() {
        var refresh = GitHubItemRefresh()
        let isNew = refresh.fail(.failed, at: now)
        #expect(isNew)
        #expect(refresh.due([first], now: now + .seconds(119)).isEmpty)
        #expect(refresh.due([first], now: now + .seconds(120)) == [first])

        let isNewAgain = refresh.fail(.failed, at: now + .seconds(120))
        #expect(!isNewAgain)
        #expect(refresh.due([first], now: now + .seconds(359)).isEmpty)

        refresh.apply([:], asked: [], at: now + .seconds(360))
        #expect(refresh.due([first], now: now + .seconds(361)) == [first])
    }

    @Test("items no conversation shows any more are let go")
    func keepDropsOthers() {
        var refresh = GitHubItemRefresh()
        refresh.apply([first: item("A"), second: item("B")], asked: [first, second], at: now)

        refresh.keep(only: [second])

        #expect(refresh.items.keys.sorted { $0.number < $1.number } == [second])
        #expect(refresh.due([first], now: now) == [first])
    }
}
