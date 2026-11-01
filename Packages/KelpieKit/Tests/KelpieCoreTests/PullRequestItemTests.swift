import KelpieCore
import Testing

struct PullRequestItemTests {
    @Test func noArgumentsOpenThePullRequestOfTheSelectedSpace() throws {
        let target = try PullRequestItem.target(in: [:])

        #expect(target.space == nil)
        #expect(target.item == .page)
    }

    @Test func aCheckOrThreadOpensWithOrWithoutASpace() throws {
        let check = try PullRequestItem.target(in: ["check": "CR_1"])
        let thread = try PullRequestItem.target(in: ["space": "scratchpad", "thread": "PRRT_1"])

        #expect(check.space == nil && check.item == .check("CR_1"))
        #expect(thread.space == .scratchpad && thread.item == .thread("PRRT_1"))
    }

    @Test func aCheckAndAThreadTogetherFail() {
        #expect(throws: CommandError.invalidArguments("pass check or thread, not both")) {
            try PullRequestItem.target(in: ["check": "CR_1", "thread": "PRRT_1"])
        }
    }

    @Test(arguments: [["check": ""], ["thread": ""]])
    func anEmptyIDFails(arguments: [String: String]) {
        #expect(throws: CommandError.invalidArguments("check and thread need an ID")) { try PullRequestItem.target(in: arguments) }
    }

    @Test func anUnknownArgumentFails() {
        #expect(throws: CommandError.invalidArguments("unknown argument url")) {
            try PullRequestItem.target(in: ["url": "https://example.com"])
        }
    }
}
