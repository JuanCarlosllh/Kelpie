import Foundation
@testable import KelpieControl
import KelpieCore
import Testing

struct SourceControlPanelWireTests {
    private func line(_ panel: SourceControlPanelSnapshot) throws -> String {
        let window = WindowSnapshot(number: 42, title: "Kelpie", isKey: true, frame: .zero, sourceControlPanel: panel)
        return try #require(String(bytes: LineCodec.encode(AppSnapshot(version: "1", windows: [window])), encoding: .utf8))
    }

    @Test func aWindowReportsWhyTheSourceControlSectionIsEmpty() throws {
        let panel = SourceControlPanelSnapshot(space: "scratchpad", absence: "scratchpad", message: "The Scratchpad has no repository.")
        #expect(try line(panel).contains(
            #""sourceControlPanel":{"absence":"scratchpad","message":"The Scratchpad has no repository.","space":"scratchpad"}"#,
        ))
    }

    @Test func aWindowReportsTheListsTheSectionShows() throws {
        let file = FileChange(path: "a.txt", previousPath: nil, status: .modified, additions: 2, deletions: 1)
        let panel = SourceControlPanelSnapshot(
            space: "/w/app/feature",
            head: "abc1234",
            branch: "feature",
            base: "main",
            uncommitted: ChangeList([file]),
            commits: [],
            moreCommits: 0,
            branchFiles: ChangeList([file]),
        )
        let json = try line(panel)
        #expect(json.contains(#""uncommitted":{"files":[{"additions":2,"deletions":1,"path":"a.txt","status":"modified"}],"more":0}"#))
        #expect(json.contains(#""base":"main","branch":"feature""#))
    }
}
