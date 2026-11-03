import Foundation
@testable import KelpieControl
import KelpieCore
import Testing

struct SidebarWireTests {
    /// Smoke reads the groups to check what the sidebar shows, in its order.
    @Test func aWindowReportsTheSortTheGroupingAndTheGroupsTheSidebarShows() throws {
        let window = WindowSnapshot(
            number: 42, title: "Kelpie", isKey: true, frame: .zero,
            projectOrder: .activity, groupBy: .status,
            sidebarGroups: [SidebarGroupSnapshot(id: "agents-none", spaces: ["3", "/w/app/fix"])],
        )

        let text = try String(bytes: LineCodec.encode(AppSnapshot(version: "1", windows: [window])), encoding: .utf8)

        #expect(text?.contains(#""projectOrder":"activity""#) == true)
        #expect(text?.contains(#""groupBy":"status""#) == true)
        #expect(text?.contains(#""sidebarGroups":[{"id":"agents-none","spaces":["3","/w/app/fix"]}]"#) == true)
    }
}
