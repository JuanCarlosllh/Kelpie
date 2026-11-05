import KelpieCore
import Testing

struct JiraIssueInputTests {
    // Catches: a key with spaces around it, or a lowercase key, read the wrong way
    @Test func aWholeKeyIsAKey() throws {
        #expect(try JiraIssueInput.classify(" ACME-12\n") == .key(#require(JiraIssueKey("ACME-12"))))
        #expect(JiraIssueInput.classify("acme-12") == .name)
    }

    // Catches: a link in angle brackets or with an uppercase scheme taken for a name
    @Test(arguments: [
        "https://acme.atlassian.net/browse/ACME-12",
        "http://acme.atlassian.net/browse/ACME-12",
        "HTTPS://acme.atlassian.net/browse/ACME-12",
        "<https://acme.atlassian.net/browse/ACME-12>",
    ])
    func aWebAddressIsALink(text: String) {
        #expect(JiraIssueInput.classify("  \(text) ") == .link(text))
    }

    // Catches: a branch that holds a key, or a name that mentions a scheme, looked up as an issue
    @Test(arguments: ["ACME-12/fix", "fix ACME-12", "see https://x", "ftp://acme.atlassian.net/browse/ACME-1", ""])
    func anythingElseIsAName(text: String) {
        #expect(JiraIssueInput.classify(text) == .name)
    }
}
