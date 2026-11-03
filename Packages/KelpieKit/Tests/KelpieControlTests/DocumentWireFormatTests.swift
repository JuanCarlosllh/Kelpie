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

    @Test func aPreviewDiffSaysSo() throws {
        let document = DocumentSnapshot(
            id: TabID(rawValue: 7),
            kind: .diff,
            location: "diff:/w/app?file=a.txt&scope=branch",
            title: "a.txt · branch",
            isEdited: false,
            isFocused: false,
            pane: nil,
            project: nil,
            worktree: nil,
            isPreview: true,
        )

        let line = try String(bytes: LineCodec.encode(AppSnapshot(version: "1", windows: [], documents: [document])), encoding: .utf8)

        #expect(line?.contains(#""isFocused":false,"isPreview":true,"kind":"diff""#) == true)
    }

    /// Smoke and agents follow a review through the files it holds and the one at the top.
    @Test func aReviewReportsItsScopeFilesAndTopFile() throws {
        let document = DocumentSnapshot(
            id: TabID(rawValue: 4),
            kind: .diff,
            location: "diff:/w/app?scope=branch",
            title: "branch · 2 files",
            isEdited: false,
            isFocused: false,
            pane: nil,
            project: nil,
            worktree: nil,
            scope: "branch",
            files: ["a.txt", "b.txt"],
            topFile: "b.txt",
            layout: "split",
        )

        let line = try String(bytes: LineCodec.encode(AppSnapshot(version: "1", windows: [], documents: [document])), encoding: .utf8)

        #expect(line?.contains(#""files":["a.txt","b.txt"]"#) == true)
        #expect(line?.contains(#""scope":"branch""#) == true)
        #expect(line?.contains(#""topFile":"b.txt""#) == true)
        #expect(line?.contains(#""layout":"split""#) == true)
    }

    /// Smoke and agents check where a reader stands by the anchor of the heading at its top.
    @Test func aReaderReportsTheHeadingAtItsTop() throws {
        let document = DocumentSnapshot(
            id: TabID(rawValue: 9),
            kind: .markdown,
            location: "/w/app/plans/plan.md",
            title: "plan.md",
            isEdited: false,
            isFocused: true,
            pane: nil,
            project: nil,
            worktree: nil,
            topHeading: "step-3",
        )

        let line = try String(bytes: LineCodec.encode(AppSnapshot(version: "1", windows: [], documents: [document])), encoding: .utf8)

        #expect(line?.contains(#""kind":"markdown""#) == true)
        #expect(line?.contains(#""topHeading":"step-3""#) == true)
    }
}
