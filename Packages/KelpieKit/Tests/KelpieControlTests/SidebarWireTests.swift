import Foundation
@testable import KelpieControl
import KelpieCore
import Testing

struct SidebarWireTests {
    @Test func aWindowReportsTheSortModeAndTheProjectsTheSidebarShowsInOrder() throws {
        let window = WindowSnapshot(
            number: 42, title: "Kelpie", isKey: true, frame: .zero,
            projectOrder: .activity, sidebarProjects: [ProjectID(rawValue: 3), ProjectID(rawValue: 1)],
        )

        let text = try String(bytes: LineCodec.encode(AppSnapshot(version: "1", windows: [window])), encoding: .utf8)

        #expect(text?.contains(#""projectOrder":"activity""#) == true)
        #expect(text?.contains(#""sidebarProjects":[3,1]"#) == true)
    }
}
