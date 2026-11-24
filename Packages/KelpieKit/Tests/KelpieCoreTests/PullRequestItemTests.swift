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

    @Test func aCommentOpensAloneOrAtALinkInIt() throws {
        let comment = try PullRequestItem.target(in: ["comment": "IC_1"])
        let link = try PullRequestItem.target(in: ["space": "scratchpad", "comment": "IC_1", "link": "https://docs.example/a"])

        #expect(comment.space == nil && comment.item == .comment("IC_1", link: nil))
        #expect(link.space == .scratchpad && link.item == .comment("IC_1", link: "https://docs.example/a"))
    }

    @Test(arguments: [["check": "CR_1", "thread": "PRRT_1"], ["check": "CR_1", "comment": "IC_1"], ["thread": "PRRT_1", "comment": "IC_1"]])
    func twoItemsTogetherFail(arguments: [String: String]) {
        #expect(throws: CommandError.invalidArguments("pass only one of check, thread or comment")) { try PullRequestItem.target(in: arguments) }
    }

    @Test(arguments: [["check": ""], ["thread": ""], ["comment": ""]])
    func anEmptyIDFails(arguments: [String: String]) {
        #expect(throws: CommandError.invalidArguments("check, thread and comment need an ID")) { try PullRequestItem.target(in: arguments) }
    }

    /// A link is opened only as part of the comment that holds it, never on its own.
    @Test(arguments: [["link": "https://docs.example/a"], ["check": "CR_1", "link": "https://docs.example/a"]])
    func aLinkWithoutACommentFails(arguments: [String: String]) {
        #expect(throws: CommandError.invalidArguments("link needs a comment")) { try PullRequestItem.target(in: arguments) }
    }

    @Test func anEmptyLinkFails() {
        #expect(throws: CommandError.invalidArguments("link needs a URL")) { try PullRequestItem.target(in: ["comment": "IC_1", "link": ""]) }
    }

    @Test func aNumberPicksAnotherPullRequestOfTheTask() throws {
        let target = try PullRequestItem.target(in: ["space": "scratchpad", "number": "2129"])

        #expect(target.number == 2129 && target.item == .page)
        #expect(try PullRequestItem.target(in: [:]).number == nil)
    }

    @Test(arguments: ["", "0", "-3", "#12", "twelve"])
    func aNumberThatIsNoPullRequestNumberFails(number: String) {
        #expect(throws: CommandError.invalidArguments("number needs a pull request number")) { try PullRequestItem.target(in: ["number": number]) }
    }

    @Test func anUnknownArgumentFails() {
        #expect(throws: CommandError.invalidArguments("unknown argument url")) {
            try PullRequestItem.target(in: ["url": "https://example.com"])
        }
    }
}
