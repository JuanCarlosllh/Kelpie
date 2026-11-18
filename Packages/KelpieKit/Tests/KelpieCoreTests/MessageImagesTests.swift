@testable import KelpieCore
import Testing

struct MessageImagesTests {
    @Test func imagesFollowTheTextAsLinesAndSplitBack() {
        let message = MessageImages.compose("Look at this\n", images: ["/o/images/a.png", "/o/images/b.jpg"])

        #expect(message == "Look at this\n\n[Image: source: /o/images/a.png]\n[Image: source: /o/images/b.jpg]")
        #expect(MessageImages.split(message) == ("Look at this", ["/o/images/a.png", "/o/images/b.jpg"]))
    }

    @Test func aMessageOfOnlyImagesHasNoText() {
        let message = MessageImages.compose("  ", images: ["/o/images/a.png"])

        #expect(message == "[Image: source: /o/images/a.png]")
        #expect(MessageImages.split(message) == ("", ["/o/images/a.png"]))
    }

    @Test func aLineInTheMiddleStaysText() {
        let text = "[Image: source: /x.png]\nwhat is this?"

        #expect(MessageImages.split(text) == (text, []))
        #expect(MessageImages.compose("hello", images: []) == "hello")
    }
}
