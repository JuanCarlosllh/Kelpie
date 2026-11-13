import KelpieCore
import Testing

/// The socket reaches these commands, so a typo must fail loudly and never open an app the table does not name.
struct FilesRequestsTests {
    @Test func theFilterTakesAnOptionalQueryAndNothingElse() throws {
        #expect(try FilesFilterRequest(arguments: [:]).query == "")
        #expect(try FilesFilterRequest(arguments: ["query": "asd"]).query == "asd")
        #expect(throws: CommandError.self) { try FilesFilterRequest(arguments: ["query": "a", "path": "/etc"]) }
    }

    @Test func openWithNamesAnEditorFromTheTable() throws {
        #expect(try FilesOpenWithRequest(arguments: ["app": "dev.zed.Zed"], root: "/r").editor.name == "Zed")
        #expect(throws: CommandError.invalidArguments("app is required")) { try FilesOpenWithRequest(arguments: [:], root: "/r") }
        #expect(throws: CommandError.self) { try FilesOpenWithRequest(arguments: ["app": "dev.zed.Zed", "path": "/etc"], root: "/r") }
    }

    @Test(arguments: ["com.apple.Terminal", "/Applications/Zed.app", ""])
    func openWithRefusesAnAppOutsideTheTable(app: String) {
        #expect(throws: CommandError.invalidArguments("\(app) is not an editor Kelpie knows; use a bundle ID such as dev.zed.Zed")) {
            try FilesOpenWithRequest(arguments: ["app": app], root: "/r")
        }
    }
}
