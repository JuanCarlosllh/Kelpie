@testable import KelpieCore
import Testing

struct JiraNamingTests {
    private static let site = "acme.atlassian.net"

    private func key(_ text: String) -> JiraIssueKey { JiraIssueKey(text)! }

    @Test(arguments: [
        ("ACME-12/fix-login", ["ACME-12"]),
        ("feature/acme-12-x", []),
        ("ISO-8601/ACME-12", ["ISO-8601", "ACME-12"]),
        ("ACME-123-x", ["ACME-123"]),
        ("ACME-12/ACME-12", ["ACME-12"]),
        ("xACME-12", []),
        ("ACME-0", []),
        ("A-1", []),
        ("A1_B-7+ACME-3", ["A1_B-7", "ACME-3"]),
    ] as [(String, [String])])
    func candidatesListEveryUppercaseKeyInOrder(branch: String, expected: [String]) {
        #expect(JiraIssueKey.candidates(in: branch).map(\.rawValue) == expected)
    }

    @Test(arguments: ["ACME-12", "  ACME-12\n", "AB1_C-9"])
    func initAcceptsOneWholeKey(text: String) {
        #expect(JiraIssueKey(text) != nil)
    }

    @Test(arguments: ["acme-12", "ACME-12 ACME-13", "ACME-012", "ACME-", "", "ACME-12/x"])
    func initRefusesAnythingButOneKey(text: String) {
        #expect(JiraIssueKey(text) == nil)
    }

    @Test(arguments: [
        "ACME-12",
        "  ACME-12  ",
        "https://acme.atlassian.net/browse/ACME-12",
        "\n<https://acme.atlassian.net/browse/ACME-12>\n",
        "https://ACME.atlassian.net./browse/ACME-12?atlOrigin=abc#comment",
        "https://acme.atlassian.net:8443/browse/acme-12",
        "http://acme.atlassian.net/jira/software/projects/ACME/issues/ACME-12",
        "https://acme.atlassian.net/jira/software/c/projects/ACME/boards/1?selectedIssue=ACME-12&atlOrigin=x",
        "https://acme.atlassian.net/jira/software/c/projects/ACME/boards/1?selectedIssue=ACME-12",
    ])
    func linkYieldsTheIssueKey(link: String) throws {
        #expect(try JiraIssueKey(link: link, site: Self.site) == key("ACME-12"))
    }

    @Test func selectedIssueWinsOverThePath() throws {
        let link = "https://acme.atlassian.net/browse/ACME-1?selectedIssue=ACME-2"
        #expect(try JiraIssueKey(link: link, site: Self.site) == key("ACME-2"))
    }

    @Test func linkOnAnotherHostIsRefusedNamingTheSite() {
        #expect(throws: CommandError.invalidArguments("the link is not on acme.atlassian.net")) {
            try JiraIssueKey(link: "https://evil.example/browse/ACME-12", site: Self.site)
        }
    }

    @Test func hostThatOnlyEndsWithTheSiteIsRefused() {
        #expect(throws: CommandError.invalidArguments("the link is not on acme.atlassian.net")) {
            try JiraIssueKey(link: "https://notacme.atlassian.net/browse/ACME-12", site: Self.site)
        }
    }

    @Test func linkWithoutAKeyIsRefused() {
        #expect(throws: CommandError.invalidArguments("the link names no Jira issue")) {
            try JiraIssueKey(link: "https://acme.atlassian.net/jira/your-work", site: Self.site)
        }
    }

    @Test(arguments: ["hello", "ftp://acme.atlassian.net/browse/ACME-12", "acme-12", ""])
    func textThatIsNeitherKeyNorWebLinkIsRefused(text: String) {
        #expect(throws: CommandError.invalidArguments("give a Jira issue link or key")) {
            try JiraIssueKey(link: text, site: Self.site)
        }
    }

    @Test func keysOrderByTheirText() {
        #expect([key("BB-1"), key("AA-2")].sorted().map(\.rawValue) == ["AA-2", "BB-1"])
    }

    @Test(arguments: [
        ("Fix login", "ACME-12/fix-login"),
        ("Don't crash on Ünïcödé", "ACME-12/dont-crash-on-unicode"),
        ("Don’t ‘quote’", "ACME-12/dont-quote"),
        ("Straße Æsir Øl Łódź Đo Œuvre", "ACME-12/strasse-aesir-ol-lodz-do-oeuvre"),
        ("Ｆｕｌｌ　ｗｉｄｔｈ", "ACME-12/full-width"),
        ("  --Wild!!  *** things--  ", "ACME-12/wild-things"),
        ("Исправить вход", "ACME-12"),
        ("修复登录", "ACME-12"),
        ("", "ACME-12"),
        ("!!!", "ACME-12"),
    ])
    func makeFoldsTheSummaryIntoASlug(summary: String, expected: String) {
        #expect(JiraBranchName.make(key: key("ACME-12"), summary: summary) == expected)
    }

    @Test func slugCutsAtTheLastDashWithinTheLimit() {
        let summary = "alpha beta gamma delta epsilon zeta eta theta iotas kappa"
        let slug = String(JiraBranchName.make(key: key("ACME-12"), summary: summary).dropFirst("ACME-12/".count))
        #expect(slug == "alpha-beta-gamma-delta-epsilon-zeta-eta-theta")
        #expect(slug.count <= JiraBranchName.slugLimit)
    }

    @Test func slugKeepsAWordThatEndsExactlyAtTheLimit() {
        let word = String(repeating: "a", count: JiraBranchName.slugLimit - 4)
        let made = JiraBranchName.make(key: key("ACME-12"), summary: "\(word) bbb ccc")
        #expect(made == "ACME-12/\(word)-bbb")
    }

    @Test func slugWithoutADashHardCutsAtTheLimit() {
        let made = JiraBranchName.make(key: key("ACME-12"), summary: String(repeating: "x", count: 80))
        #expect(made == "ACME-12/" + String(repeating: "x", count: JiraBranchName.slugLimit))
    }

    @Test func slugNeverEndsInADashAfterTheCut() {
        let summary = String(repeating: "a", count: 49) + " b"
        let made = JiraBranchName.make(key: key("ACME-12"), summary: summary)
        #expect(made == "ACME-12/" + String(repeating: "a", count: 49))
    }

    @Test func worktreeFolderIsLowercasedKeyAndBranchKeepsTheSlash() throws {
        let name = try WorktreeName(JiraBranchName.make(key: key("ACME-12"), summary: "Fix login"))
        #expect(name.folder == "acme-12-fix-login")
        #expect(name.branch == "ACME-12/fix-login")
    }

    static let hostileSummaries = [
        "a\u{200D}b", "x\u{200C}y", "1\u{FE0F}\u{20E3} step one", "a\u{20DD} circled", "e\u{0301}\u{0301}\u{0301}",
        "👨\u{200D}👩\u{200D}👧 family", "..", "a..b", "x.lock", "x.lock/y", "@{u}", "@", "a~b^c:d?e*f[g\\h",
        "-leading", "trailing-", "tab\tsep", "line\nbreak", "slash/inside", ".hidden", "end.", "/", "a//b",
        "Ѐ Привет мир", "Ωmega", "ǅ ǈ ǋ", "ﬁne ﬂow", "ａｂｃ", "x\u{0000}y", "x\u{007F}y",
        String(repeating: "word ", count: 400),
        String(repeating: "a\u{200D}", count: 60),
    ]

    private func refusal(of link: String) -> CommandError? {
        do {
            _ = try JiraIssueKey(link: link, site: Self.site)
            return nil
        } catch {
            return error
        }
    }

    // Catches: a key at the very start or end of the branch, or after a newline, is lost by an anchor or lookahead bug
    @Test(arguments: [
        ("ABC-1", ["ABC-1"]),
        ("feature/ABC-7", ["ABC-7"]),
        ("ABC-1/DEF-22/GHI-333", ["ABC-1", "DEF-22", "GHI-333"]),
        ("ABC-1-and-DEF-22", ["ABC-1", "DEF-22"]),
        ("ABC-1\nDEF-2", ["ABC-1", "DEF-2"]),
        ("ABC-1\r\nDEF-2", ["ABC-1", "DEF-2"]),
        ("ABC-1234567/x", ["ABC-1234567"]),
    ] as [(String, [String])])
    func candidatesFindEveryKeyAtEveryEdge(branch: String, expected: [String]) {
        #expect(JiraIssueKey.candidates(in: branch).map(\.rawValue) == expected)
    }

    // Catches: a key invented from an underscore, a missing project, a missing number or a non-ASCII digit
    @Test(arguments: ["ABC_1", "ABC-", "-12", "ABC-\u{0665}"])
    func candidatesIgnoreWhatIsNotAKey(branch: String) {
        #expect(JiraIssueKey.candidates(in: branch).isEmpty)
    }

    // Catches: a link with a fragment, a port, a dot after the host, a user part or odd whitespace is refused
    @Test(arguments: [
        " \n<https://acme.atlassian.net/browse/ABC-1?atlOrigin=xyz&utm_source=slack>\t",
        "https://acme.atlassian.net:443/browse/ABC-1",
        "https://acme.atlassian.net/browse/ABC-1/",
        "https://acme.atlassian.net/jira/software/projects/ABC/issues/ABC-1?filter=x",
        "https://acme.atlassian.net/?selectedIssue=abc-1",
        "https://user@acme.atlassian.net/browse/ABC-1",
        "<ABC-1>",
        "\u{00A0}ABC-1\u{2003}",
    ])
    func linkReachesTheKeyThroughNoise(link: String) throws {
        #expect(try JiraIssueKey(link: link, site: Self.site).rawValue == "ABC-1")
    }

    // Catches: a link whose host only contains, starts with or hides the site is taken for the site
    @Test(arguments: [
        "https://acme.atlassian.net.evil.example/browse/ABC-1",
        "https://www.acme.atlassian.net/browse/ABC-1",
        "https://acme.atlassian.net@evil.example/browse/ABC-1",
        "https://evil.example/browse/ABC-1?next=https://acme.atlassian.net/browse/ABC-1",
        "https://evil.example/browse/ABC-1#acme.atlassian.net",
        "https://evil.example/acme.atlassian.net/browse/ABC-1",
    ])
    func linkHidingTheSiteInAnotherHostIsRefusedNamingTheSite(link: String) {
        guard case let .invalidArguments(message) = refusal(of: link) else {
            Issue.record("accepted \(link)")
            return
        }
        #expect(message.contains(Self.site))
    }

    // Catches: a scheme that is not http(s), or a link with no host, slips through with the key in its path
    @Test(arguments: [
        "javascript://acme.atlassian.net/browse/ABC-1",
        "file:///browse/ABC-1",
        "//acme.atlassian.net/browse/ABC-1",
        "/browse/ABC-1x",
        "   ",
        "<>",
        "ABC-1 and DEF-2",
    ])
    func linkWithoutAWebHostIsRefused(link: String) {
        #expect(refusal(of: link) != nil)
    }

    // Catches: a link on the site with no issue returns a key guessed from the project, board or a bad selectedIssue
    @Test(arguments: [
        "https://acme.atlassian.net/jira/software/projects/ABC/boards/1",
        "https://acme.atlassian.net/browse/ABC",
        "https://acme.atlassian.net/browse/ABC-0",
        "https://acme.atlassian.net/jira/software/projects/ABC/boards/1?selectedIssue=nonsense",
    ])
    func linkOnTheSiteWithNoIssueIsRefused(link: String) {
        #expect(refusal(of: link) != nil)
    }

    // Catches: an apostrophe, ligature, decomposed accent, full-width letter or dotted capital I becomes a dash or stays non-ASCII
    @Test(arguments: [
        ("Crème brûlée à la Zoë", "creme-brulee-a-la-zoe"),
        ("Straße über Grüße", "strasse-uber-grusse"),
        ("Cafe\u{301} au lait", "cafe-au-lait"),
        ("İstanbul", "istanbul"),
        ("iOS: v1.2.3_release!!", "ios-v1-2-3-release"),
        ("Fix 日本語 bug", "fix-bug"),
    ])
    func summaryIsFoldedToLowercaseAscii(summary: String, slug: String) {
        #expect(JiraBranchName.make(key: key("ABC-12"), summary: summary) == "ABC-12/\(slug)")
    }

    // Catches: a summary with no Latin letters yields "ABC-12/" or a dash-only slug
    @Test(arguments: ["   ", "🙂", "العربية", "\u{200D}", "\n\t", "---"])
    func summaryWithoutAsciiLettersYieldsTheKeyAlone(summary: String) {
        #expect(JiraBranchName.make(key: key("ABC-12"), summary: summary) == "ABC-12")
    }

    // Catches: an off-by-one that cuts a slug of exactly 50 characters
    @Test func slugOfExactlyFiftyCharactersIsKept() {
        let slug = [12, 12, 12, 11].map { String(repeating: "a", count: $0) }.joined(separator: "-")
        #expect(slug.count == JiraBranchName.slugLimit)
        #expect(JiraBranchName.make(key: key("ABC-1"), summary: slug) == "ABC-1/\(slug)")
    }

    // Catches: a character outside a-z, 0-9 and dash reaches the branch, or the slug ends or doubles a dash
    @Test(arguments: hostileSummaries)
    func slugOfAnySummaryIsPlainAsciiWithSingleDashes(summary: String) {
        let name = JiraBranchName.make(key: key("ABC-1"), summary: summary)
        guard let slash = name.firstIndex(of: "/") else {
            #expect(name == "ABC-1")
            return
        }
        let slug = String(name[name.index(after: slash)...])
        let plain = slug.unicodeScalars.allSatisfy {
            ($0.value >= 0x61 && $0.value <= 0x7A) || ($0.value >= 0x30 && $0.value <= 0x39) || $0.value == 0x2D
        }
        #expect(plain)
        #expect(!slug.isEmpty)
        #expect(!slug.hasPrefix("-") && !slug.hasSuffix("-"))
        #expect(!slug.contains("--"))
        #expect(slug.unicodeScalars.count <= JiraBranchName.slugLimit)
    }

    // Catches: WorktreeName rewrites or refuses the generated branch, so the worktree opens on another branch
    @Test(arguments: hostileSummaries + ["Fix the login", "日本語"])
    func worktreeNameKeepsTheGeneratedBranchUnchanged(summary: String) throws {
        let name = JiraBranchName.make(key: key("ABC-1"), summary: summary)
        #expect(try WorktreeName(name).branch == name)
    }
}
