@testable import KelpieCore
import Testing

struct InspectorSectionTests {
    /// The icon bar shows the sections in this order, which the user chose.
    @Test func theBarOrderIsFilesThenSourceControlThenPullRequestThenIssue() {
        #expect(InspectorSection.allCases.map(\.title) == ["Files", "Source Control", "Pull Request", "Issue"])
        #expect(InspectorSection.allCases.map(\.symbol) == ["folder", "arrow.triangle.branch", "arrow.triangle.pull", "ticket"])
    }

    @Test(arguments: InspectorSection.allCases)
    func eachSectionIsSelectedByItsName(section: InspectorSection) throws {
        #expect(try InspectorSection.target(in: ["section": section.rawValue]) == section)
    }

    @Test func aMissingSectionIsRequired() {
        #expect(throws: CommandError.invalidArguments("section is required")) { try InspectorSection.target(in: [:]) }
    }

    @Test(arguments: ["git", "Files", "", "pull-request"])
    func anUnknownSectionListsTheValidNames(argument: String) {
        #expect(throws: CommandError.invalidArguments("section must be one of files, sourceControl, pullRequest, issue")) {
            try InspectorSection.target(in: ["section": argument])
        }
    }

    @Test func anExtraArgumentIsRejected() {
        #expect(throws: CommandError.invalidArguments("unknown argument space")) {
            try InspectorSection.target(in: ["section": "files", "space": "scratchpad"])
        }
    }

    @Test func bothCommandsAreBuiltIn() {
        #expect(CommandDescriptor.toggleInspector.id.rawValue == "inspector.toggle")
        #expect(CommandDescriptor.selectInspectorSection.id.rawValue == "inspector.select")
    }
}
