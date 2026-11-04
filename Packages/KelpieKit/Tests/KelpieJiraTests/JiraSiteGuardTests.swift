import Foundation
import KelpieCore
@testable import KelpieJira
import Testing

struct JiraSiteGuardTests {
    private static let key = JiraIssueKey("EX-1")!

    private static func waited(_ header: String?) -> Duration?? {
        let fields = header.map { ["Retry-After": $0] }
        let url = URL(string: "https://acme.atlassian.net/x")!
        let response = HTTPURLResponse(url: url, statusCode: 429, httpVersion: nil, headerFields: fields)!
        do {
            try JiraReply.check(response)
            return nil
        } catch let JiraError.rateLimited(retryAfter) {
            return .some(retryAfter)
        } catch {
            return nil
        }
    }

    private static func site(_ site: String) -> JiraCredentials {
        JiraCredentials(site: site, email: "me@example.com", token: "secret-token")
    }

    // Catches: a Retry-After that overflows, goes negative or is infinite sleeps the refresh for days or traps
    @Test(
        "Retry-After clamps every numeric form to 1 to 600 seconds",
        arguments: [
            ("inf", 600), ("Infinity", 600), ("1e400", 600), ("1e3", 600), ("9223372036854775808", 600),
            ("-inf", 1), ("0", 1), ("0.4", 1), ("45", 45), ("600", 600),
        ] as [(String, Int)],
    )
    func retryAfterNumericForms(_ header: String, _ seconds: Int) {
        #expect(Self.waited(header) == .some(.some(.seconds(seconds))))
    }

    // Catches: a Retry-After that is not a number becomes a wait or a crash
    @Test("a Retry-After that is not a number names no wait", arguments: ["nan", "NaN", "-nan", "", "soon"])
    func retryAfterNotANumber(_ header: String) {
        #expect(Self.waited(header) == .some(nil))
    }

    // Catches: a 429 without Retry-After invents a wait
    @Test("a 429 without Retry-After names no wait")
    func retryAfterMissing() {
        #expect(Self.waited(nil) == .some(nil))
    }

    // Catches: a configured site that is not a bare host steers the credentials to another host
    @Test(
        "a site that carries more than a host name builds no request",
        arguments: [
            "evil.com/", "evil.com?", "evil.com#", "a@evil.com", "user:pw@acme.atlassian.net", "acme.atlassian.net:443",
            "acme.atlassian.net\n", "\nacme.atlassian.net", "acme.atlassian.net ", " acme.atlassian.net", "acme.atlassian.net\t",
            "acme..atlassian.net", ".acme.atlassian.net", "acme.atlassian.net.", "-acme.atlassian.net", "acme-.atlassian.net",
            "acme_x.atlassian.net", "[::1]", "::1", "acme.atlassian.net\\@evil.com", "acme.atlassian.net\r\nX-Injected: 1",
            "acme.atlassian.net\u{0}", "acm\u{E9}.atlassian.net", "acme\u{301}.atlassian.net", "\u{FF41}cme.atlassian.net",
            "-oProxyCommand=x", " ",
        ],
    )
    func siteWithMoreThanAHost(_ site: String) {
        #expect(throws: JiraError.invalidSite) { try JiraRequest.bulkFetch([Self.key], with: Self.site(site)) }
    }

    // Catches: the site check refuses a real host name, so no issue ever loads
    @Test(
        "a real host name still gets an https request to its own root",
        arguments: ["acme.atlassian.net", "ACME.Atlassian.NET", "a", "a-b.c-d.example", "xn--caf-dma.example", "localhost", "a1.b2"],
    )
    func realSiteGetsHTTPS(_ site: String) throws {
        let request = try JiraRequest.bulkFetch([Self.key], with: Self.site(site))
        #expect(request.url?.scheme == "https")
        #expect(request.url?.host(percentEncoded: false)?.lowercased() == site.lowercased())
        #expect(request.url?.path == "/rest/api/3/issue/bulkfetch")
        #expect(request.url?.port == nil)
    }

    // Catches: an icon behind userinfo, a lookalike host or a trailing dot receives the Authorization header
    @Test(
        "an icon on another origin than the site is refused",
        arguments: [
            "https://acme.atlassian.net:443/x", "https://acme.atlassian.net@evil.com/x", "https://acme.atlassian.net.evil.com/x",
            "https://evil.com/acme.atlassian.net", "http://acme.atlassian.net/x", "//acme.atlassian.net/x", "https://acme.atlassian.net./x",
        ],
    )
    func iconOnAnotherOrigin(_ link: String) throws {
        let url = try #require(URL(string: link))
        #expect(throws: JiraError.foreignHost) { try JiraRequest.icon(at: url, with: Self.site("acme.atlassian.net")) }
    }

    // Catches: a parser mismatch makes the host the check saw differ from the host the request carries
    @Test(
        "an icon request carries the host that was checked",
        arguments: ["https://evil.com\\@acme.atlassian.net/x", "https://acme.atlassian.net\\@evil.com/x", "https://acme.atlassian.net%2F@evil.com/x"],
    )
    func iconRequestCarriesCheckedHost(_ link: String) {
        guard let url = URL(string: link), let request = try? JiraRequest.icon(at: url, with: Self.site("acme.atlassian.net")) else { return }
        #expect(request.url?.host(percentEncoded: false)?.lowercased() == "acme.atlassian.net")
    }

    // Catches: the host check is case sensitive, so a real icon is refused
    @Test("an icon on the site in any letter case is accepted")
    func iconInAnyCase() throws {
        let url = try #require(URL(string: "HTTPS://ACME.ATLASSIAN.NET/rest/api/3/universal_avatar/view/type/issuetype/avatar/1?size=medium"))
        let request = try JiraRequest.icon(at: url, with: Self.site("Acme.Atlassian.Net"))
        #expect(request.value(forHTTPHeaderField: "Authorization") != nil)
    }
}
