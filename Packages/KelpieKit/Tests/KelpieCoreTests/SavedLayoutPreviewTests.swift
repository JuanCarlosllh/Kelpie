import Foundation
import KelpieCore
import Testing

struct SavedLayoutPreviewTests {
    @Test func thePreviewedWorkerSurvivesARelaunchAndAnOlderFileLoadsWithoutOne() throws {
        let session = try #require(SessionID(rawValue: "aaaaaaaaaaaa"))
        var layout = SavedLayout()
        layout.previewedWorker = session
        let reloaded = try JSONDecoder().decode(SavedLayout.self, from: JSONEncoder().encode(layout))

        let restored = reloaded.restoring(running: [], projects: [], home: "/h", documentExists: { _ in false }, folderExists: { _ in true })
        #expect(restored.layout.previewedWorker == session)
        let older = Data(#"{"version":1,"lastTerminalID":0,"lastPaneID":0,"spaces":[],"terminals":[]}"#.utf8)
        #expect(try JSONDecoder().decode(SavedLayout.self, from: older).previewedWorker == nil)
    }
}
