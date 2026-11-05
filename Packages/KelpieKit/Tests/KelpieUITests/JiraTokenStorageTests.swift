import Foundation
import KelpieCore
@testable import KelpieUI
import Testing

private final class AttackKeychain: SecretStoring, @unchecked Sendable {
    private var hasEntered = false
    private let gate = DispatchSemaphore(value: 0)
    private let lock = NSLock()
    private var items: [String: String] = [:]
    private var armed = false
    private var mainThreadCalls = 0
    private var failure: SecretError?

    var onMainThread: Int { lock.withLock { mainThreadCalls } }
    func item(_ account: String) -> String? { lock.withLock { items[account] } }
    func preload(_ account: String, _ secret: String) { lock.withLock { items[account] = secret } }
    func holdNextWrite() { lock.withLock { armed = true } }
    func release() { gate.signal() }
    var didEnter: Bool { lock.withLock { hasEntered } }
    func failWrites(with error: SecretError?) { lock.withLock { failure = error } }

    func read(_ account: String) async throws(SecretError) -> String? { item(account) }
    func contains(_ account: String) -> Bool { item(account) != nil }

    func save(_ secret: String, for account: String) throws(SecretError) {
        if let error = begin() { throw error }
        lock.withLock { items[account] = secret }
    }

    func delete(_ account: String) throws(SecretError) {
        if let error = begin() { throw error }
        lock.withLock { items[account] = nil }
    }

    private func begin() -> SecretError? {
        let hold = lock.withLock {
            if Thread.isMainThread { mainThreadCalls += 1 }
            defer { armed = false }
            return armed
        }
        if hold {
            lock.withLock { hasEntered = true }
            _ = gate.wait(timeout: .now() + 10)
        }
        return lock.withLock { failure }
    }
}

@MainActor
private final class AttackStore: SettingsStoring {
    var current: SettingValues
    init(_ values: SettingValues) { current = values }
    func load() -> SettingValues { current }
    func save(_ values: SettingValues) throws(SettingsStoreError) { current = values }
}

@MainActor
private final class AttackSinks: TerminalConfiguring, FileListConfiguring, ReviewConfiguring {
    func apply(_: SettingValues) throws(TerminalError) {}
    func inherited(_: SettingKey) -> InheritedSetting { InheritedSetting(value: nil, isFromGhosttyConfig: false) }
    func apply(_: FileVisibility) {}
    func apply(_: DiffLayout) {}
    func apply(_: DiffOptions) {}
}

extension AttackSinks: EditorConfiguring, MarkdownConfiguring, AppIconConfiguring {
    func apply(_: EditorSettings) {}
    func apply(_: MarkdownWidth) {}
    func apply(_: AppIconStyle) {}
}

@MainActor
private final class AttackJira: JiraConfiguring {
    func apply(_: JiraAccount) {}
    func tokenChanged() {}
}

@MainActor
private struct Rig {
    let model: SettingsModel
    let keychain = AttackKeychain()
    let sinks = AttackSinks()
    let jira = AttackJira()
    let store: AttackStore

    init(site: String? = "acme.atlassian.net", email: String? = "me@x.com", stored token: String? = nil, extra: [SettingKey: SettingValue] = [:]) {
        var stored = extra
        if let site { stored["jira.site"] = .string(site) }
        if let email { stored["jira.email"] = .string(email) }
        let values = SettingValues(stored: stored)
        if let token { keychain.preload("me@x.com@acme.atlassian.net", token) }
        store = AttackStore(values)
        model = SettingsModel(
            values: values, store: store, terminal: sinks, files: sinks, reviews: sinks, editors: sinks, readers: sinks,
            icons: sinks, secrets: keychain, jira: jira,
        )
    }

    static let account = "me@x.com@acme.atlassian.net"
}

private func message(of body: () throws -> Void) -> String? {
    do {
        try body()
        return nil
    } catch {
        return String(describing: error)
    }
}

@MainActor
private func waitUntilEntered(_ keychain: AttackKeychain) async -> Bool {
    for _ in 0 ..< 2000 where !keychain.didEnter {
        try? await Task.sleep(for: .milliseconds(5))
    }
    return keychain.didEnter
}

@MainActor
@Suite("Jira token storage", .serialized)
struct JiraTokenStorageTests {
    // Catches: a whitespace-only paste is trimmed to empty and deletes the token that was saved
    @Test func savingBlankPasteKeepsTheStoredToken() async {
        let rig = Rig(stored: "tok-1")
        #expect(rig.model.hasJiraToken)
        await rig.model.saveToken("  \n")
        #expect(rig.keychain.item(Rig.account) == "tok-1")
        #expect(rig.model.hasJiraToken)
    }

    // Catches: a failed Keychain write puts the token into the problem text shown and reported by state
    @Test func failedSaveNeverQuotesTheToken() async throws {
        let rig = Rig()
        rig.keychain.failWrites(with: .failed(-25293))
        await rig.model.saveToken("s3cr3t-value")
        let encoded = try #require(String(bytes: JSONEncoder().encode(rig.model.jiraSnapshot), encoding: .utf8))
        #expect(!encoded.contains("s3cr3t-value"))
        #expect(rig.model.jiraProblem != nil)
        #expect(!rig.model.hasJiraToken)
    }

    // Catches: a token typed into the settings file by hand is echoed by the state snapshot
    @Test func tokenWrittenIntoTheSettingsFileDoesNotAppearInState() throws {
        let rig = Rig(extra: ["jira.token": .string("hunter2-hand-edited")])
        let window = SettingsWindow(model: rig.model, registry: CommandRegistry())
        let encoded = try #require(String(bytes: JSONEncoder().encode(window.snapshot()), encoding: .utf8))
        #expect(!encoded.contains("hunter2-hand-edited"))
    }

    // Catches: a write queued behind a blocked Keychain prompt takes the site changed meanwhile and stores the token under it
    @Test func queuedSaveKeepsTheAccountOfTheMomentOfTheClick() async throws {
        let rig = Rig()
        rig.keychain.holdNextWrite()
        let first = Task { await rig.model.saveToken("tok-1") }
        #expect(await waitUntilEntered(rig.keychain))
        let before = rig.model.tokenWrite
        let second = Task { await rig.model.saveToken("tok-2") }
        for _ in 0 ..< 200 where rig.model.tokenWrite == before { await Task.yield() }
        try rig.model.set("jira.site", to: "other.example.com")
        rig.keychain.release()
        await first.value
        await second.value
        #expect(rig.keychain.item("me@x.com@other.example.com") == nil)
        #expect(rig.keychain.item(Rig.account) == "tok-2")
    }

    // Catches: a write that finishes after the site changed marks the new site as holding a token
    @Test func inFlightSaveDoesNotMarkAnotherSiteAsSaved() async throws {
        let rig = Rig()
        rig.keychain.holdNextWrite()
        let write = Task { await rig.model.saveToken("tok-1") }
        #expect(await waitUntilEntered(rig.keychain))
        try rig.model.set("jira.site", to: "other.example.com")
        rig.keychain.release()
        await write.value
        #expect(rig.keychain.item(Rig.account) == "tok-1")
        #expect(!rig.model.hasJiraToken)
        try rig.model.set("jira.site", to: "https://ACME.atlassian.net/")
        #expect(rig.model.hasJiraToken)
    }

    // Catches: a Remove queued right after a Save lands first and leaves the token in the Keychain
    @Test func saveThenRemoveEndsWithoutToken() async {
        let rig = Rig()
        rig.keychain.holdNextWrite()
        let save = Task { await rig.model.saveToken("tok-1") }
        #expect(await waitUntilEntered(rig.keychain))
        let remove = Task { await rig.model.removeToken() }
        await Task.yield()
        rig.keychain.release()
        await save.value
        await remove.value
        #expect(rig.keychain.item(Rig.account) == nil)
        #expect(!rig.model.hasJiraToken)
    }

    // Catches: a Save queued right after a Remove is overtaken and the new token is lost
    @Test func removeThenSaveEndsWithTheNewToken() async {
        let rig = Rig(stored: "old")
        rig.keychain.holdNextWrite()
        let remove = Task { await rig.model.removeToken() }
        #expect(await waitUntilEntered(rig.keychain))
        let save = Task { await rig.model.saveToken("  new\n") }
        await Task.yield()
        rig.keychain.release()
        await remove.value
        await save.value
        #expect(rig.keychain.item(Rig.account) == "new")
        #expect(rig.model.hasJiraToken)
    }

    // Catches: a changed site keeps reporting the token of the old site, or an email in another case loses it
    @Test func tokenFollowsTheSiteAndIgnoresEmailCase() throws {
        let rig = Rig(stored: "tok-1")
        try rig.model.set("jira.site", to: "other.example.com")
        #expect(!rig.model.jiraSnapshot.hasToken)
        try rig.model.set("jira.site", to: "acme.atlassian.net")
        try rig.model.set("jira.email", to: "  ME@X.com \n")
        #expect(rig.model.jiraSnapshot.hasToken)
        #expect(rig.store.current.stored["jira.email"] == .string("ME@X.com"))
    }

    // Catches: a Reset queued behind a slow write deletes the token of the site changed meanwhile, or leaves the clicked one
    @Test func queuedResetDeletesTheTokenOfTheAccountOfTheClick() async throws {
        let rig = Rig()
        rig.keychain.preload("me@x.com@other.example.com", "keep")
        rig.keychain.holdNextWrite()
        let save = Task { await rig.model.saveToken("tok-1") }
        #expect(await waitUntilEntered(rig.keychain))
        try rig.model.reset("jira.token")
        try rig.model.set("jira.site", to: "other.example.com")
        rig.keychain.release()
        await save.value
        await rig.model.tokenWrite?.value
        #expect(rig.keychain.item(Rig.account) == nil)
        #expect(rig.keychain.item("me@x.com@other.example.com") == "keep")
        #expect(rig.model.hasJiraToken)
    }

    // Catches: Remove or Reset without a site or an email deletes some token anyway, or fails without saying why
    @Test(arguments: [(nil, "me@x.com"), ("acme.atlassian.net", nil)] as [(String?, String?)])
    func removeAndResetWithoutAnAccountDeleteNothingAndSayWhy(site: String?, email: String?) async throws {
        let rig = Rig(site: site, email: email, stored: "tok-1")
        await rig.model.removeToken()
        #expect(rig.model.jiraProblem != nil)
        try rig.model.set("jira.site", to: "acme.atlassian.net")
        try rig.model.set("jira.email", to: "me@x.com")
        #expect(rig.model.jiraProblem == nil)
        try rig.model.reset("jira.email")
        try rig.model.reset("jira.token")
        await rig.model.tokenWrite?.value
        #expect(rig.keychain.item(Rig.account) == "tok-1")
        #expect(rig.model.jiraProblem != nil)
    }
}
