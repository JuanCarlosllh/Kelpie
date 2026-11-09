import Foundation
import KelpieCore
import Testing

private func storedEmail(_ text: String) -> String? {
    (try? SettingValues().setting("jira.email", to: text))?.stored["jira.email"]?.text
}

@Suite("Jira settings input")
struct JiraSettingsInputTests {
    @Test(arguments: [
        (" \tMe@X.com\r\n", "Me@X.com"),
        ("me@x.com\u{A0}", "me@x.com"),
    ])
    // Catches: a pasted line break or no-break space stays in the email and the Basic header gives a 401
    func emailIsTrimmed(input: String, expected: String) {
        #expect(storedEmail(input) == expected)
    }

    @Test(arguments: ["", "  \n", "me@x.com\nX-Injected: 1", "me@x.com\0", "\"me@x.com\""])
    // Catches: an empty or multi-line email is stored and breaks the account name
    func emailRefusesBlankAndControlCharacters(input: String) {
        #expect(storedEmail(input) == nil)
    }

    // Catches: a token found in the settings file counts as an effective value
    @Test func tokenInTheSettingsFileIsNeverEffective() {
        let values = SettingValues(stored: ["jira.token": .string("s3cr3t-value")])
        #expect(values.effective("jira.token") == nil)
    }

    @Test(arguments: ["token", "password", "api key", "jira", "email", "atlassian"])
    // Catches: the Jira rows are missing from the search of the settings window
    func searchFindsTheJiraRows(query: String) {
        let sections = SettingsSearch.matches(query, in: BuiltInSettings.all) ?? []
        #expect(sections.contains { $0.section == .jira })
    }

    // Catches: a section is listed in the window without any row. Extensions shows its own page instead.
    @Test func everySectionHasRows() {
        for section in SettingSection.allCases where section != .extensions {
            #expect(BuiltInSettings.all.contains { $0.section == section }, "\(section.rawValue)")
        }
    }
}
