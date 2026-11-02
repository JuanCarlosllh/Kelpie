import Foundation
import KelpieCore
@testable import KelpieUI
import Testing

/// Open With must offer only apps that can open the folder, in the table's order.
struct InstalledEditorsTests {
    @Test func onlyEditorsThatLaunchServicesFindsAreKeptInTableOrder() {
        let found = ["dev.zed.Zed": URL(filePath: "/Applications/Zed.app"), "com.apple.dt.Xcode": URL(filePath: "/Applications/Xcode.app")]

        let installed = InstalledEditors.current { found[$0] }

        #expect(installed.map(\.id) == ["com.apple.dt.Xcode", "dev.zed.Zed"])
        #expect(installed.first?.application == URL(filePath: "/Applications/Xcode.app"))
    }

    @Test func everyEditorFoundOnThisMacExistsOnDisk() {
        for editor in InstalledEditors.current() {
            #expect(FileManager.default.fileExists(atPath: editor.application.path(percentEncoded: false)))
        }
    }
}
