import Foundation
@testable import KelpieCore
import Testing

/// Add to Kelpie must show only on an extension's store page, and the update service's reply decides what Kelpie downloads.
struct ChromeWebStoreTests {
    private static let ublock = "ddkjiahejlhfcafbddmgiahcphecmpfh"

    private func fixture(_ name: String) throws -> Data {
        try Data(contentsOf: URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent().appending(path: "Fixtures/\(name)"))
    }

    @Test("Catches: Add to Kelpie missing on a store page the user can reach", arguments: [
        "https://chromewebstore.google.com/detail/ublock-origin-lite/ddkjiahejlhfcafbddmgiahcphecmpfh",
        "https://chromewebstore.google.com/detail/ddkjiahejlhfcafbddmgiahcphecmpfh",
        "https://chromewebstore.google.com/detail/ublock-origin-lite/ddkjiahejlhfcafbddmgiahcphecmpfh?hl=es&pli=1",
        "https://chromewebstore.google.com/detail/ublock-origin-lite/ddkjiahejlhfcafbddmgiahcphecmpfh/",
        "https://chromewebstore.google.com/detail/ddkjiahejlhfcafbddmgiahcphecmpfh/reviews",
        "https://chrome.google.com/webstore/detail/ublock-origin-lite/ddkjiahejlhfcafbddmgiahcphecmpfh",
    ])
    func aDetailPageNamesItsExtension(page: String) throws {
        #expect(try ChromeWebStore.extensionID(from: #require(URL(string: page))) == Self.ublock)
    }

    @Test("Catches: Add to Kelpie on a page that is not an extension, or a lookalike host", arguments: [
        "http://chromewebstore.google.com/detail/ublock-origin-lite/ddkjiahejlhfcafbddmgiahcphecmpfh",
        "https://chromewebstore.google.com.evil.example/detail/x/ddkjiahejlhfcafbddmgiahcphecmpfh",
        "https://evil.example/detail/x/ddkjiahejlhfcafbddmgiahcphecmpfh",
        "https://chromewebstore.google.com/category/extensions",
        "https://chromewebstore.google.com/detail/ublock-origin-lite/ddkjiahejlhfcafbddmgiahcphecmpfz",
        "https://chromewebstore.google.com/detail/ublock-origin-lite/ddkjiahejlhfcafbddmgiahcphecmpf",
        "https://chromewebstore.google.com/detail/a/b/ddkjiahejlhfcafbddmgiahcphecmpfh",
        "https://chrome.google.com/detail/ublock-origin-lite/ddkjiahejlhfcafbddmgiahcphecmpfh",
        "https://chromewebstore.google.com/",
    ])
    func otherPagesNameNone(page: String) throws {
        #expect(try ChromeWebStore.extensionID(from: #require(URL(string: page))) == nil)
    }

    /// The service answered this form with curl, and it reads `&` and `=` inside `x` only when they are escaped.
    @Test func oneRequestAsksForEveryExtension() {
        let url = ChromeWebStore.updateCheckURL(for: [(Self.ublock, "2026.1001.0"), ("aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa", ChromeWebStore.noVersion)])

        #expect(url.absoluteString == "https://clients2.google.com/service/update2/crx?response=updatecheck&prodversion=140.0&acceptformat=crx3"
            + "&x=id%3D\(Self.ublock)%26v%3D2026.1001.0%26uc&x=id%3Daaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa%26v%3D0.0.0.0%26uc")
    }

    @Test("Catches: a version with a separator splits the request into another extension")
    func aStrangeVersionStaysInsideItsParameter() throws {
        let url = ChromeWebStore.updateCheckURL(for: [(Self.ublock, "1&x=id=evil")])
        let query = try #require(url.query(percentEncoded: true))

        #expect(query.components(separatedBy: "&x=").count == 2)
        #expect(query.hasSuffix("v%3D1%2526x%253Did%253Devil%26uc"))
    }

    /// The service decodes `x` once more and reads the result as a query of its own.
    @Test("Catches: an id with a separator adds a parameter to its extension's request")
    func aStrangeIdStaysInsideItsParameter() throws {
        let url = ChromeWebStore.updateCheckURL(for: [("a&v=9&x=id=evil", "1")])
        let asked = try #require(URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first { $0.name == "x" }?.value)
        var inner = URLComponents()
        inner.percentEncodedQuery = asked

        #expect(inner.queryItems == [
            URLQueryItem(name: "id", value: "a&v=9&x=id=evil"),
            URLQueryItem(name: "v", value: "1"),
            URLQueryItem(name: "uc", value: nil),
        ])
    }

    @Test func anUpdateNamesItsPackageSizeAndHash() throws {
        let checks = try ChromeWebStore.updateChecks(in: fixture("update-check.xml"))

        guard case let .available(version, package, size, sha256)? = checks[Self.ublock] else {
            Issue.record("no update in \(checks)")
            return
        }
        #expect(version == "2026.1103.1743")
        #expect(package.host() == "clients2.googleusercontent.com")
        #expect(package.lastPathComponent == "DDKJIAHEJLHFCAFBDDMGIAHCPHECMPFH_2026_1103_1743_0.crx")
        #expect(size == 9_092_445)
        #expect(sha256 == "b290f77cde930116cf6d15c89427097204ad4a8958281a090619df49cf760e4a")
    }

    @Test func aCurrentExtensionAndAnUnknownOneAreNoUpdate() throws {
        let checks = try ChromeWebStore.updateChecks(in: fixture("update-check-noupdate.xml"))

        #expect(checks == [
            Self.ublock: .current,
            "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa": .unavailable(status: "error-unknownApplication"),
        ])
    }

    private static func reply(check attributes: String) -> String {
        #"<gupdate><app appid="\#(ublock)" status="ok"><updatecheck \#(attributes)/></app></gupdate>"#
    }

    @Test("Catches: an error page or a reply without a hash starts a download that nothing can verify", arguments: [
        "<html><body>Service unavailable</body></html>",
        "not xml at all",
        reply(check: #"status="ok" version="1" codebase="https://x.example/a.crx" size="9""#),
        reply(check: #"status="ok" version="1" codebase="https://x.example/a.crx" size="9" hash_sha256="abc""#),
        #"<gupdate><app status="ok"><updatecheck status="noupdate"/></app></gupdate>"#,
    ])
    func aMalformedReplyIsRefused(reply: String) {
        #expect(throws: UpdateReplyError.self) { try ChromeWebStore.updateChecks(in: Data(reply.utf8)) }
    }

    /// The store answered 200 with curl for each of these tabs, so a user can be standing on one.
    @Test("Catches: no Add to Kelpie on the Reviews, Support or Related tab of an extension's page", arguments: ["reviews", "support", "related"])
    func aTabOfADetailPageNamesItsExtension(tab: String) throws {
        let page = "https://chromewebstore.google.com/detail/ublock-origin-lite/ddkjiahejlhfcafbddmgiahcphecmpfh/\(tab)?hl=es"

        #expect(try ChromeWebStore.extensionID(from: #require(URL(string: page))) == Self.ublock)
    }

    @Test("Catches: a slug in another script breaks the page's id")
    func aSlugInAnotherScriptStillNamesItsExtension() throws {
        let page = "https://chromewebstore.google.com/detail/%E6%97%A5%E6%9C%AC%E8%AA%9E/ddkjiahejlhfcafbddmgiahcphecmpfh"

        #expect(try ChromeWebStore.extensionID(from: #require(URL(string: page))) == Self.ublock)
    }

    @Test("Catches: a look-alike host, or an id with more than a tab after it, passes for a store page", arguments: [
        "https://evilchromewebstore.google.com/detail/x/ddkjiahejlhfcafbddmgiahcphecmpfh",
        "https://chromewebstore.google.com@evil.example/detail/x/ddkjiahejlhfcafbddmgiahcphecmpfh",
        "https://chromewebstore.google.com/webstore/detail/x/ddkjiahejlhfcafbddmgiahcphecmpfh",
        "https://chromewebstore.google.com/detail/ddkjiahejlhfcafbddmgiahcphecmpfh/reviews/x",
        "https://chromewebstore.google.com/detail/x?id=ddkjiahejlhfcafbddmgiahcphecmpfh",
        "https://chromewebstore.google.com/detail/x#ddkjiahejlhfcafbddmgiahcphecmpfh",
        "https://chromewebstore.google.com/search/ddkjiahejlhfcafbddmgiahcphecmpfh",
    ])
    func moreLookalikesNameNone(page: String) throws {
        #expect(try ChromeWebStore.extensionID(from: #require(URL(string: page))) == nil)
    }

    @Test("Catches: an ok app whose check carries another status is read as up to date, or sinks the whole reply")
    func anUnexpectedCheckStatusIsUnavailable() throws {
        let checks = try ChromeWebStore.updateChecks(in: Data(Self.reply(check: #"status="error-internal""#).utf8))

        #expect(checks == [Self.ublock: .unavailable(status: "error-internal")])
    }

    @Test("Catches: an app with no check takes the next app's check, or sinks the reply")
    func anAppWithoutACheckIsLeftOut() throws {
        let other = "bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb"
        let xml = #"<gupdate><app appid="\#(Self.ublock)" status="ok"/><app appid="\#(other)" status="ok"><updatecheck status="noupdate"/></app></gupdate>"#

        #expect(try ChromeWebStore.updateChecks(in: Data(xml.utf8)) == [other: .current])
    }

    /// The service echoes one app element per `x`, so a caller that passes an id twice gets it twice.
    @Test("Catches: an extension asked twice makes the reply look malformed")
    func anExtensionAskedTwiceAnswersOnce() throws {
        let app = #"<app appid="\#(Self.ublock)" cohort="1::" cohortname="" status="ok"><updatecheck _esbAllowlist="true" status="noupdate"/></app>"#
        let root = #"<gupdate xmlns="http://www.google.com/update2/response" protocol="2.0" server="prod">"#
        let xml = #"<?xml version="1.0" encoding="UTF-8"?>\#(root)\#(app)\#(app)</gupdate>"#

        #expect(try ChromeWebStore.updateChecks(in: Data(xml.utf8)) == [Self.ublock: .current])
    }

    @Test("Catches: an upper-case hash never matches the digest Kelpie computes of the download")
    func aHashIsKeptInLowerCase() throws {
        let hash = "B290F77CDE930116CF6D15C89427097204AD4A8958281A090619DF49CF760E4A"
        let reply = Self.reply(check: #"status="ok" version="1.2.3" codebase="https://x.example/a.crx" size="9" hash_sha256="\#(hash)""#)

        guard case let .available(_, _, _, sha256)? = try ChromeWebStore.updateChecks(in: Data(reply.utf8))[Self.ublock] else {
            Issue.record("no update")
            return
        }
        #expect(sha256 == "b290f77cde930116cf6d15c89427097204ad4a8958281a090619df49cf760e4a")
    }

    private static let digest = String(repeating: "a", count: 64)

    @Test("Catches: an update with no version, no package, a size that is not a number or a hash that is not hex starts an unverifiable download", arguments: [
        reply(check: #"status="ok" codebase="https://x.example/a.crx" size="9" hash_sha256="\#(digest)""#),
        reply(check: #"status="ok" version="1" size="9" hash_sha256="\#(digest)""#),
        reply(check: #"status="ok" version="1" codebase="https://x.example/a.crx" size="nine" hash_sha256="\#(digest)""#),
        reply(check: #"status="ok" version="1" codebase="https://x.example/a.crx" size="9" hash_sha256="\#(String(repeating: "z", count: 64))""#),
    ])
    func anIncompleteUpdateIsRefused(reply: String) {
        #expect(throws: UpdateReplyError.self) { try ChromeWebStore.updateChecks(in: Data(reply.utf8)) }
    }

    @Test("Catches: a plain http, file or relative package, a size of zero or less, an empty version or non-ASCII hex passes for an update", arguments: [
        reply(check: #"status="ok" version="1" codebase="http://x.example/a.crx" size="9" hash_sha256="\#(digest)""#),
        reply(check: #"status="ok" version="1" codebase="file:///tmp/a.crx" size="9" hash_sha256="\#(digest)""#),
        reply(check: #"status="ok" version="1" codebase="a.crx" size="9" hash_sha256="\#(digest)""#),
        reply(check: #"status="ok" version="1" codebase="https://x.example/a.crx" size="0" hash_sha256="\#(digest)""#),
        reply(check: #"status="ok" version="1" codebase="https://x.example/a.crx" size="-1" hash_sha256="\#(digest)""#),
        reply(check: #"status="ok" version="" codebase="https://x.example/a.crx" size="9" hash_sha256="\#(digest)""#),
        reply(check: #"status="ok" version="1" codebase="https://x.example/a.crx" size="9" hash_sha256="\#(String(repeating: "\u{FF41}", count: 64))""#),
    ])
    func anUpdateKelpieCannotTrustIsRefused(reply: String) {
        #expect(throws: UpdateReplyError.self) { try ChromeWebStore.updateChecks(in: Data(reply.utf8)) }
    }

    @Test("Catches: a check outside any app is taken as the last app's answer, or dropped without a word", arguments: [
        #"<gupdate><app appid="\#(ublock)" status="ok"/><updatecheck status="noupdate"/></gupdate>"#,
        #"<gupdate><updatecheck status="noupdate"/></gupdate>"#,
    ])
    func aCheckOutsideAnAppIsRefused(reply: String) {
        #expect(throws: UpdateReplyError.self) { try ChromeWebStore.updateChecks(in: Data(reply.utf8)) }
    }

    @Test("Catches: a refused app takes the check inside it, or a second answer for one extension replaces the first", arguments: [
        (#"<app appid="\#(ublock)" status="error-internal"><updatecheck status="noupdate"/></app>"#, UpdateCheck.unavailable(status: "error-internal")),
        (#"<app appid="\#(ublock)" status="ok"><updatecheck status="noupdate"/></app><app appid="\#(ublock)" status="error-internal"/>"#, .current),
    ])
    func theFirstAnswerForAnExtensionCounts(apps: String, answer: UpdateCheck) throws {
        #expect(try ChromeWebStore.updateChecks(in: Data("<gupdate>\(apps)</gupdate>".utf8)) == [Self.ublock: answer])
    }

    @Test("Catches: a slug of 32 letters a to p is taken for the id, or the tab for the id of a slugless page", arguments: ["", "/reviews", "/support"])
    func aSlugThatLooksLikeAnIDIsNotTheID(tab: String) throws {
        let slug = "abcdefghijklmnopabcdefghijklmnop"
        let page = "https://chromewebstore.google.com/detail/\(slug)/\(Self.ublock)\(tab)"

        #expect(try ChromeWebStore.extensionID(from: #require(URL(string: page))) == Self.ublock)
    }

    @Test("Catches: a slugged page with a tab and more after it passes for a store page", arguments: [
        "https://chromewebstore.google.com/detail/ublock-origin-lite/ddkjiahejlhfcafbddmgiahcphecmpfh/reviews/x",
        "https://chromewebstore.google.com/detail/ddkjiahejlhfcafbddmgiahcphecmpfh/reviews/x/y",
        "https://chromewebstore.google.com/detail/ublock-origin-lite/tab/ddkjiahejlhfcafbddmgiahcphecmpfh",
    ])
    func moreThanATabAfterTheIDNamesNone(page: String) throws {
        #expect(try ChromeWebStore.extensionID(from: #require(URL(string: page))) == nil)
    }
}
