import Foundation
@testable import KelpieControl
import KelpieCore
import Testing

/// Scripts find file tabs in `documents`, and `terminals` keeps its shape for the scripts that read it today.
struct DocumentWireFormatTests {
    @Test func documentsEncodeToPinnedJSONBesideAnUnchangedTerminalList() throws {
        let document = DocumentSnapshot(
            id: TabID(rawValue: 6),
            kind: .file,
            location: "/w/app/README.md",
            title: "README.md",
            isEdited: true,
            isFocused: false,
            pane: PaneID(rawValue: 3),
            project: ProjectID(rawValue: 1),
            worktree: nil,
        )

        let line = try LineCodec.encode(AppSnapshot(version: "1", windows: [], documents: [document]))

        #expect(String(bytes: line, encoding: .utf8) == #"{"documents":[{"id":6,"isEdited":true,"isFocused":false,"kind":"file","#
            + #""location":"/w/app/README.md","pane":3,"project":1,"title":"README.md"}],"layouts":[],"projects":[],"#
            + #""terminals":[],"version":"1","windows":[],"worktrees":[]}"# + "\n")
    }
}
