import KelpieCore
import Testing

struct JiraSiteTests {
    // Catches: a pasted browser URL is refused, or keeps its path and case, so requests go to a wrong host
    @Test(
        "the host of a bare name or an http(s) URL, lowercased and trimmed",
        arguments: [
            ("acme.atlassian.net", "acme.atlassian.net"),
            ("ACME.Atlassian.NET", "acme.atlassian.net"),
            ("https://ACME.atlassian.net/jira", "acme.atlassian.net"),
            ("https://acme.atlassian.net/browse/EX-1?focus=1#c", "acme.atlassian.net"),
            ("HTTP://acme.atlassian.net", "acme.atlassian.net"),
            ("https://acme.atlassian.net?x", "acme.atlassian.net"),
            ("  acme.atlassian.net\n", "acme.atlassian.net"),
            ("\thttps://acme.atlassian.net/\n", "acme.atlassian.net"),
        ] as [(String, String)],
    )
    func hostOfAcceptedText(_ text: String, _ host: String) {
        #expect(JiraSite.host(from: text) == host)
    }

    // Catches: userinfo, a port or a path without a host steers the credentials to another host
    @Test(
        "no host for text that is more or less than a plain DNS name",
        arguments: [
            "", "   ", "/jira", "https://", "https:///jira", "acme.atlassian.net/x?y", "acme atlassian.net",
            "https://evil.com@acme.atlassian.net", "https://acme.atlassian.net@evil.com/", "https://user:pw@acme.atlassian.net",
            "https://acme.atlassian.net\\@evil.com", "acme.atlassian.net:443", "https://acme.atlassian.net:8443/",
            "ftp://acme.atlassian.net", "javascript://acme.atlassian.net", "https://acme..atlassian.net", "https://[::1]/",
        ],
    )
    func noHost(_ text: String) {
        #expect(JiraSite.host(from: text) == nil)
    }

    // Catches: the shared check lets the stored site differ from what the request builder accepts
    @Test func everyHostItReturnsIsABareHost() throws {
        let host = try #require(JiraSite.host(from: "https://Acme-1.atlassian.net/x"))
        #expect(JiraSite.isBareHost(host))
        #expect(!JiraSite.isBareHost("acme.atlassian.net/"))
    }
}

extension JiraSiteTests {
    // Catches: a lookalike or control character passes the host check and reaches the Authorization target
    @Test(
        "no host for lookalike, control and option-like text",
        arguments: [
            "-oProxyCommand=touch /tmp/x", "//acme.atlassian.net", "acme.atlassian.net\u{0}", "acme\u{301}.atlassian.net",
            "acme\u{200B}.atlassian.net", "аcme.atlassian.net", "ａｃｍｅ.atlassian.net", "https://acme.atlassian.net\u{202E}",
        ],
    )
    func noHostForLookalikeText(_ text: String) {
        #expect(JiraSite.host(from: text) == nil)
    }
}
