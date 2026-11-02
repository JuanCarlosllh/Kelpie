import Foundation
import KelpieCore
import Testing

/// Open With lists this table in order, and `files.openWith` takes its IDs, so a duplicate would open the wrong app.
struct ExternalEditorsTests {
    @Test func eachEditorHasItsOwnBundleID() {
        #expect(Set(ExternalEditors.all.map(\.id)).count == ExternalEditors.all.count)
    }

    @Test func theMenuReadsInNameOrder() {
        let names = ExternalEditors.all.map(\.name)

        #expect(names == names.sorted { $0.localizedStandardCompare($1) == .orderedAscending })
    }

    @Test func anIDFindsItsEditor() {
        #expect(ExternalEditors.editor(id: "dev.zed.Zed")?.name == "Zed")
        #expect(ExternalEditors.editor(id: "com.apple.finder") == nil)
    }
}
