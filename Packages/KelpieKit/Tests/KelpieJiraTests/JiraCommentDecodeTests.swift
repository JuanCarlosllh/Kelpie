import Foundation
import KelpieCore
@testable import KelpieJira
import Testing

extension JiraDetailsWireTests {
    // Catches: one undecodable comment hides the readable ones, or CR in a comment body leaves its quote
    @Test
    func anUndecodableCommentIsSkippedAndTheOthersKeepTheirContainers() throws {
        let code = #"{"type":"text","text":"a\rb","marks":[{"type":"code"}]}"#
        let body = #"{"type":"doc","content":[{"type":"blockquote","content":[{"type":"paragraph","content":[\#(code)]}]}]}"#
        let stamp = "2024-05-03T10:15:30.123+0100"
        let comments = """
        {"id":"1","created":"\(stamp)","body":\(body)},
        {"id":"2","body":{"type":"doc"}},
        "oops",
        {"id":"3","created":"\(stamp)","body":{"type":"doc","content":[{"nope":1},{"type":"paragraph","content":[{"type":"text","text":"ok"}]}]}}
        """
        let details = try attackRead(comments: attackComments(comments, total: 3))
        #expect(details.comments.map(\.id) == ["1", "3"])
        #expect(details.comments.first?.body.contains("\r") == false)
        #expect(details.comments.last?.body == "ok")
        #expect(details.commentCount == 3)
    }
}
