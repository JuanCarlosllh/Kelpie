import AppKit
import KelpieCore

@MainActor
final class JiraTasks {
    private typealias TokenRead = Task<Result<String?, SecretError>, Never>

    let finder: any JiraIssueFinding
    private let secrets: any SecretStoring
    private(set) var account: JiraAccount?
    private var refresh = JiraRefresh()
    private var tokenRead: TokenRead?
    /// Bumped by every reset, so a reply for an older account or token is dropped.
    private var generation = 0
    private var askingGeneration: Int?
    /// The keys a refresh asked for while another request ran, which the running one asks for once it ends.
    private var waitingKeys: Set<JiraIssueKey>?
    /// The issue keys each conversation list shows near the screen, on the site.
    private var mentions: [ObjectIdentifier: Set<JiraIssueKey>] = [:]
    private var detailCache: [JiraIssueKey: (details: IssueDetails, read: ContinuousClock.Instant)] = [:]
    private var icons: [URL: NSImage] = [:]
    private var iconsAsked: Set<URL> = []
    private var loggedIconFailure = false
    /// Set once a Keychain read finds no token, until the account or the token changes.
    private(set) var lacksToken = false
    /// Shared by every details read of one account and token; a failed read is dropped so the next one tries again.
    private var fieldRead: Task<JiraFieldIDs?, Never>?
    var onChange: (() -> Void)?
    var onProblem: ((String?) -> Void)?

    private(set) var problem: String? {
        didSet { if problem != oldValue { onProblem?(problem) } }
    }

    /// A site and an email are set and no Keychain read has found the token missing.
    var isConfigured: Bool {
        account?.keychainAccount != nil && !lacksToken
    }

    init(finder: any JiraIssueFinding, secrets: any SecretStoring) {
        self.finder = finder
        self.secrets = secrets
    }

    /// Settings call this on every change, so an unchanged account keeps its issues and token.
    @discardableResult
    func configure(_ account: JiraAccount) -> Bool {
        guard account != self.account else { return false }
        self.account = account
        icons = [:]
        iconsAsked = []
        reset()
        return true
    }

    func tokenChanged() {
        iconsAsked = Set(icons.keys)
        reset()
    }

    /// `mentioned` are the keys conversations show, asked for and kept as a branch's are.
    func refresh(branches: [String], mentioned: Set<JiraIssueKey> = []) async {
        await refresh(keys: Set(branches.flatMap(JiraIssueKey.candidates(in:))).union(mentioned))
    }

    private func refresh(keys: Set<JiraIssueKey>) async {
        refresh.keep(only: keys)
        let started = generation
        guard account?.keychainAccount != nil else { return }
        guard askingGeneration != started else {
            waitingKeys = keys
            return
        }
        askingGeneration = started
        await askDue(keys, generation: started)
        if askingGeneration == started { askingGeneration = nil }
        if let next = waitingKeys, started == generation {
            waitingKeys = nil
            await refresh(keys: next)
        }
    }

    private func askDue(_ keys: Set<JiraIssueKey>, generation started: Int) async {
        let due = refresh.due(keys, now: .now)
        guard !due.isEmpty || !missingIcons.isEmpty, let credentials = await credentials(), started == generation else { return }
        if !due.isEmpty { await ask(due, with: credentials, generation: started) }
        guard started == generation else { return }
        await fetchIcons(missingIcons, with: credentials, generation: started)
    }

    /// Shares the refresh's backoff and `Retry-After`, since both ask the same site.
    func searchIssues(_ text: String) async throws(IssueError) -> [JiraIssue] {
        let started = generation
        guard let credentials = await credentials(), started == generation else {
            if !isConfigured { throw IssueError(Self.searchSetup, settings: "jira") }
            throw IssueError(problem ?? Self.accountChanged)
        }
        if refresh.isWaiting(at: .now), let error = refresh.lastError { throw Self.issueError(error) }
        let finder = finder
        let outcome = await Task { () -> Result<[JiraIssue], JiraError> in
            do throws(JiraError) { return try await .success(finder.search(text, with: credentials)) } catch { return .failure(error) }
        }.value
        guard started == generation else { throw IssueError(Self.accountChanged) }
        switch outcome {
        case let .success(issues):
            refresh.apply([:], asked: [], at: .now)
            problem = nil
            await fetchIcons(Set(issues.compactMap(\.typeIcon)), with: credentials, generation: started)
            return issues
        case let .failure(error):
            if refresh.fail(error, at: .now) {
                Log.jira.error("Jira search failed: \(error.description, privacy: .public)")
            }
            problem = error.description
            throw Self.issueError(error)
        }
    }

    static let searchSetup = "Add the site, email and API token in Settings > Jira to search issues."
    private static let accountChanged = "the Jira account changed"

    private static func issueError(_ error: JiraError) -> IssueError {
        let wait: Duration? = if case let .rateLimited(retryAfter) = error { retryAfter } else { nil }
        return IssueError(error.description, retryAfter: wait)
    }

    func issue(forBranch branch: String) -> JiraIssue? {
        refresh.issue(forBranch: branch)
    }

    func icon(for issue: JiraIssue) -> NSImage? {
        issue.typeIcon.flatMap { icons[$0] }
    }

    func icon(at url: URL) -> NSImage? {
        icons[url]
    }

    func hasAsked(_ key: JiraIssueKey) -> Bool {
        refresh.hasAsked(key)
    }

    /// The details of one issue for the Issue section. The field catalog is read once per account and token.
    func readDetails(of key: JiraIssueKey) async throws(IssueError) -> IssueDetails {
        let started = generation
        guard let credentials = await credentials(), started == generation else {
            throw IssueError(problem ?? "add the site, email and token in Settings > Jira")
        }
        let finder = finder
        let read = fieldRead ?? Task {
            do throws(JiraError) {
                return try await finder.fieldIDs(with: credentials)
            } catch {
                Log.jira.error("Jira fields not read, team and sprint stay hidden: \(error.description, privacy: .public)")
                return nil
            }
        }
        fieldRead = read
        let found = await read.value
        guard started == generation else { throw IssueError("the Jira account changed") }
        if found == nil, fieldRead == read { fieldRead = nil }
        let fields = found ?? JiraFieldIDs(team: nil, sprint: nil)
        let outcome = await Task { () -> Result<IssueDetails, JiraError> in
            do throws(JiraError) { return try await .success(finder.details(of: key, fields: fields, with: credentials)) } catch { return .failure(error) }
        }.value
        guard started == generation else { throw IssueError("the Jira account changed") }
        switch outcome {
        case let .success(details): return details
        case let .failure(error):
            let wait: Duration? = if case let .rateLimited(retryAfter) = error { retryAfter } else { nil }
            throw IssueError(error.description, retryAfter: wait)
        }
    }

    func browseURL(for issue: JiraIssue) -> URL? {
        account?.site.flatMap { URL(string: "https://\($0)/browse/\(issue.key.rawValue)") }
    }

    func remember(_ issue: JiraIssue) {
        refresh.apply([issue.key: issue], asked: [issue.key], at: .now)
        onChange?()
    }

    private func reset() {
        refresh = JiraRefresh()
        waitingKeys = nil
        detailCache = [:]
        tokenRead = nil
        lacksToken = false
        fieldRead = nil
        problem = nil
        generation += 1
        onChange?()
    }

    /// One read per account and token, shared by every caller; a denied read stays denied until a reset.
    func credentials() async -> JiraCredentials? {
        guard let site = account?.site, let email = account?.email, let keychainAccount = account?.keychainAccount else { return nil }
        let read = tokenRead ?? startRead(of: keychainAccount)
        tokenRead = read
        let started = generation
        let result = await read.value
        guard started == generation else { return nil }
        switch result {
        case let .success(token?): return JiraCredentials(site: site, email: email, token: token)
        case .success(nil):
            lacksToken = true
            return nil
        case let .failure(error):
            problem = error.description
            return nil
        }
    }

    private func startRead(of keychainAccount: String) -> TokenRead {
        let secrets = secrets
        return Task {
            do throws(SecretError) {
                return try await .success(secrets.read(keychainAccount))
            } catch {
                Log.jira.error("Jira token not read: \(error.description, privacy: .public)")
                return .failure(error)
            }
        }
    }

    /// Runs in a task of its own: a cancelled request would read as a failure.
    private func ask(_ due: [JiraIssueKey], with credentials: JiraCredentials, generation started: Int) async {
        let finder = finder
        let outcome = await Task { () -> Result<[JiraIssueKey: JiraIssue], JiraError> in
            do throws(JiraError) {
                return try await .success(finder.issues(for: due, with: credentials))
            } catch {
                return .failure(error)
            }
        }.value
        guard started == generation else { return }
        switch outcome {
        case let .success(found):
            refresh.apply(found, asked: due, at: .now)
            problem = nil
        case let .failure(error):
            if refresh.fail(error, at: .now) {
                Log.jira.error("Jira issues not read: \(error.description, privacy: .public)")
            }
            problem = error.description
        }
        onChange?()
    }

    private var missingIcons: Set<URL> {
        Set(refresh.issues.values.compactMap(\.typeIcon)).subtracting(iconsAsked)
    }

    private func fetchIcons(_ wanted: Set<URL>, with credentials: JiraCredentials, generation started: Int) async {
        let urls = wanted.subtracting(iconsAsked)
        guard !urls.isEmpty else { return }
        iconsAsked.formUnion(urls)
        let finder = finder
        let fetched = await Task {
            await withTaskGroup(of: (URL, Result<Data, JiraError>).self) { group in
                for url in urls {
                    group.addTask {
                        do throws(JiraError) {
                            return try await (url, .success(finder.icon(at: url, with: credentials)))
                        } catch {
                            return (url, .failure(error))
                        }
                    }
                }
                var fetched: [URL: Result<Data, JiraError>] = [:]
                for await (url, result) in group {
                    fetched[url] = result
                }
                return fetched
            }
        }.value
        guard started == generation else { return }
        for (url, result) in fetched {
            if case let .success(data) = result, let image = NSImage(data: data) {
                icons[url] = image
            } else if !loggedIconFailure {
                loggedIconFailure = true
                Log.jira.error("a Jira issue type icon was not loaded")
            }
        }
        onChange?()
    }
}

/// The issues that conversations' chips show, and the keys each list shows near the screen.
extension JiraTasks {
    var issues: [JiraIssueKey: JiraIssue] {
        refresh.issues
    }

    var mentioned: Set<JiraIssueKey> {
        mentions.values.reduce(into: []) { $0.formUnion($1) }
    }

    /// The details a chip's card shows, read once and kept as long as an issue is.
    func cachedDetails(of key: JiraIssueKey) async -> IssueDetails? {
        if let known = detailCache[key], .now - known.read < JiraRefresh.maximumAge { return known.details }
        guard let details = try? await readDetails(of: key) else { return nil }
        detailCache[key] = (details, .now)
        return details
    }

    /// True when the list shows a key not asked for yet, which is worth a refresh now.
    func mention(_ keys: Set<JiraIssueKey>, from list: ObjectIdentifier) -> Bool {
        mentions[list] = keys.isEmpty ? nil : keys
        return keys.contains { !refresh.hasAsked($0) }
    }
}
