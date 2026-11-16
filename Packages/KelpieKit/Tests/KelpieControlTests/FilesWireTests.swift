import Foundation
@testable import KelpieControl
import KelpieCore
import Testing

struct FilesWireTests {
    @Test func aFileChangeAnswersWithThePathItCreated() throws {
        let response = ControlResponse.answered(id: "files.duplicate", output: .path("/r/src/main copy.swift"))

        let line = try LineCodec.encode(response)
        let text = try #require(String(bytes: line, encoding: .utf8))

        #expect(text.contains("/r/src/main copy.swift"))
        #expect(try LineCodec.decode(ControlResponse.self, from: line, maxBytes: LineCodec.maxResponseBytes) == response)
    }

    @Test func aMoveAnswersWithEveryNewPath() throws {
        let response = ControlResponse.answered(id: "files.move", output: .paths(["/r/docs/a, b.md", "/r/docs/main.swift"]))

        let line = try LineCodec.encode(response)

        #expect(try LineCodec.decode(ControlResponse.self, from: line, maxBytes: LineCodec.maxResponseBytes) == response)
    }
}
