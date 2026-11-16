import Foundation
import KelpieCore
import Synchronization

/// Records every request, answers from a table, and can hold issue requests until released.
actor RecordingJira: JiraIssueFinding {
    static let icon = Data(#"<svg xmlns="http://www.w3.org/2000/svg" width="16" height="16"><rect width="16" height="16"/></svg>"#.utf8)

    private(set) var issueCalls: [(keys: [JiraIssueKey], credentials: JiraCredentials)] = []
    private(set) var iconCalls: [URL] = []
    private(set) var fieldCalls = 0
    private(set) var detailCalls: [(key: JiraIssueKey, fields: JiraFieldIDs)] = []
    private var fields = JiraFieldIDs(team: "customfield_10001", sprint: nil)
    private var detailFailure: JiraError?
    private var known: [JiraIssueKey: JiraIssue] = [:]
    private var failure: JiraError?
    private var failingIcons: Set<URL> = []
    private var isHolding = false
    private var held: [CheckedContinuation<Void, Never>] = []

    func know(_ issues: [JiraIssue]) {
        for issue in issues {
            known[issue.key] = issue
        }
    }

    func fail(with error: JiraError?) { failure = error }
    func failIcon(at url: URL) { failingIcons.insert(url) }
    func hold() { isHolding = true }

    func release() {
        isHolding = false
        held.forEach { $0.resume() }
        held = []
    }

    func issues(for keys: [JiraIssueKey], with credentials: JiraCredentials) async throws(JiraError) -> [JiraIssueKey: JiraIssue] {
        issueCalls.append((keys, credentials))
        if isHolding { await withCheckedContinuation { held.append($0) } }
        if let failure { throw failure }
        return known.filter { keys.contains($0.key) }
    }

    private(set) var searchCalls: [(text: String, credentials: JiraCredentials)] = []

    /// Matches a key or summary word in any letter case, as Jira's picker does.
    func search(_ text: String, with credentials: JiraCredentials) async throws(JiraError) -> [JiraIssue] {
        searchCalls.append((text, credentials))
        if isHolding { await withCheckedContinuation { held.append($0) } }
        if let failure { throw failure }
        return known.values
            .filter { $0.key.rawValue.localizedCaseInsensitiveContains(text) || $0.summary.localizedCaseInsensitiveContains(text) }
            .sorted { $0.key < $1.key }
    }

    func failDetails(with error: JiraError?) { detailFailure = error }

    func fieldIDs(with _: JiraCredentials) async throws(JiraError) -> JiraFieldIDs {
        fieldCalls += 1
        return fields
    }

    /// Answers with the issue that `know` gave, as the details of a known key.
    func details(of key: JiraIssueKey, fields: JiraFieldIDs, with _: JiraCredentials) async throws(JiraError) -> IssueDetails {
        detailCalls.append((key, fields))
        if isHolding { await withCheckedContinuation { held.append($0) } }
        if let detailFailure { throw detailFailure }
        guard let issue = known[key] else { throw .failed(status: 404) }
        var details = IssueDetails(summary: IssueSummary(
            key: key.rawValue,
            title: issue.summary,
            status: IssueStatus(name: issue.status, category: issue.category),
            typeName: issue.typeName,
            typeIcon: issue.typeIcon,
            url: URL(string: "https://acme.atlassian.net/browse/\(key.rawValue)"),
        ))
        details.team = fields.team.map { _ in "Platform" }
        return details
    }

    func icon(at url: URL, with _: JiraCredentials) async throws(JiraError) -> Data {
        iconCalls.append(url)
        if failingIcons.contains(url) { throw .failed(status: 404) }
        return Self.icon
    }
}

/// An in-memory Keychain that counts reads, answers them a little later, and can refuse them.
final class CountedSecrets: SecretStoring {
    private let state = Mutex((tokens: [String: String](), failure: SecretError?.none, reads: 0))
    var reads: Int { state.withLock { $0.reads } }

    func keep(_ token: String, for account: String) { state.withLock { $0.tokens[account] = token } }
    func fail(with error: SecretError?) { state.withLock { $0.failure = error } }

    func read(_ account: String) async throws(SecretError) -> String? {
        let (token, failure) = state.withLock { state in
            state.reads += 1
            return (state.tokens[account], state.failure)
        }
        try? await Task.sleep(for: .milliseconds(50))
        if let failure { throw failure }
        return token
    }

    func contains(_ account: String) -> Bool { state.withLock { $0.tokens[account] != nil } }
    func save(_ secret: String, for account: String) throws(SecretError) { keep(secret, for: account) }
    func delete(_ account: String) throws(SecretError) { state.withLock { $0.tokens[account] = nil } }
}

@MainActor
final class ShownJira: JiraConfiguring {
    private(set) var accounts: [JiraAccount] = []
    private(set) var tokenChanges = 0

    func apply(_ account: JiraAccount) {
        accounts.append(account)
    }

    func tokenChanged() {
        tokenChanges += 1
    }
}

/// An in-memory Keychain by account, which can fail on demand and tells whether a write ran on the main thread.
final class KeptSecrets: SecretStoring {
    private let state = Mutex((tokens: [String: String](), failure: SecretError?.none, wroteOnMainThread: false))
    var tokens: [String: String] { state.withLock { $0.tokens } }
    var wroteOnMainThread: Bool { state.withLock { $0.wroteOnMainThread } }

    func fail(with error: SecretError?) { state.withLock { $0.failure = error } }
    func read(_ account: String) async throws(SecretError) -> String? { tokens[account] }
    func contains(_ account: String) -> Bool { tokens[account] != nil }
    func save(_ secret: String, for account: String) throws(SecretError) { try write(secret, account) }
    func delete(_ account: String) throws(SecretError) { try write(nil, account) }

    private func write(_ secret: String?, _ account: String) throws(SecretError) {
        let onMain = Thread.isMainThread
        let failure = state.withLock { state in
            state.wroteOnMainThread = state.wroteOnMainThread || onMain
            if state.failure == nil { state.tokens[account] = secret }
            return state.failure
        }
        if let failure { throw failure }
    }
}
