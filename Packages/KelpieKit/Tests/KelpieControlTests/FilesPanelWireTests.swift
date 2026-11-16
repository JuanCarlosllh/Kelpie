import Foundation
@testable import KelpieControl
import KelpieCore
import Testing

struct FilesPanelWireTests {
    /// Smoke reads the rows to check the filter, the toggles and refresh.
    @Test func aWindowReportsWhatTheFilesSectionShows() throws {
        let panel = FilesPanelSnapshot(
            root: "/w/app", query: "asd", isListing: false, rows: ["src/", "src/asd.swift"], selected: ["src/asd.swift"], matchCount: 1,
            editors: ["dev.zed.Zed"],
        )
        let window = WindowSnapshot(number: 1, title: "", isKey: true, frame: .zero, filesPanel: panel)

        let line = try LineCodec.encode(AppSnapshot(version: "1", windows: [window]))

        #expect(String(bytes: line, encoding: .utf8)?.contains(
            #""filesPanel":{"editors":["dev.zed.Zed"],"isListing":false,"matchCount":1,"query":"asd","root":"/w/app","#
                + #""rows":["src/","src/asd.swift"],"selected":["src/asd.swift"]}"#,
        ) == true)
    }
}
