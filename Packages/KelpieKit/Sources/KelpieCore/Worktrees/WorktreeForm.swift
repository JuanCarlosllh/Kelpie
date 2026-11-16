/// What the New Worktree sheet holds. It sends `worktree.create` its arguments.
public struct WorktreeForm: Equatable, Sendable {
    public enum Segment: String, CaseIterable, Sendable {
        case smart
        case branch
        case name
    }

    /// Another project has other branches, so its base and suggestions wait for its own.
    public var project: ProjectID {
        didSet {
            guard project != oldValue else { return }
            base = ""
            defaultBase = nil
            branches = []
            sparse.listed = [:]
        }
    }

    /// Start from. The project's default base until the user picks another.
    public private(set) var base = ""
    /// Why the created worktree may not start where the user expects. The sheet stays open to show it.
    public private(set) var createdNote: String?
    var defaultBase: String?
    var branches: [ListedBranch] = []
    public private(set) var segment: Segment
    /// The Smart text that waits for the tracker's answer.
    public private(set) var lookup: String?
    public private(set) var isCreating = false
    /// Why the last creation failed.
    public internal(set) var failure: String?
    /// Overrides the branch the source gives, and stays empty to keep it.
    public private(set) var branchName = ""
    private var texts: [Segment: String] = [:]
    var smartNote: String?
    var smartSearch = SmartSearch()
    var branchList = BranchList()
    var sparse = SparseChoice()

    public init(project: ProjectID, hasTracker: Bool, lastSegment: Segment? = nil) {
        self.project = project
        let remembered = lastSegment == .smart && !hasTracker ? nil : lastSegment
        segment = remembered ?? (hasTracker ? .smart : .name)
    }

    public var text: String {
        texts[segment, default: ""]
    }

    /// The issue summary, why the issue could not be found, or a lookup in progress.
    public var note: String? {
        segment == .smart ? smartNote ?? smartSearch.problem?.description : nil
    }

    public var canCreate: Bool {
        guard !isCreating, createdNote == nil, hasCheckoutToCreate else { return false }
        return switch segment {
        case .branch: existingBranch != nil
        case .smart: hasIssue
        case .name: !trimmedText.isEmpty
        }
    }

    public var arguments: [String: String] {
        var arguments = ["project": String(project.rawValue)]
        if let sparseArgument { arguments["sparse"] = sparseArgument }
        let source = switch segment {
        case .branch: "existing"
        case .smart where JiraIssueInput.classify(trimmedText) != .name: "issue"
        case .smart, .name: "name"
        }
        arguments[source] = trimmedText
        guard segment != .branch else { return arguments }
        let base = base.trimmingCharacters(in: .whitespacesAndNewlines)
        if !base.isEmpty, base != defaultBase { arguments["base"] = base }
        let branch = branchName.trimmingCharacters(in: .whitespacesAndNewlines)
        if !branch.isEmpty { arguments["branch"] = branch }
        return arguments
    }

    /// A key sent as an issue gets its slug from the tracker only on creation.
    public var branchNamePlaceholder: String {
        guard segment != .branch else { return "The chosen branch" }
        return switch JiraIssueInput.classify(trimmedText) {
        case let .key(key) where segment == .smart: "\(key)/…"
        case .link: "From the issue"
        case .name where segment == .smart && !hasIssue: "From the issue"
        case .key, .name: (try? WorktreeName(trimmedText))?.branch ?? (segment == .smart ? "From the issue" : "Same as the name")
        }
    }

    /// A base that names a listed branch was picked, so the whole list stays on offer.
    public var baseSuggestions: [String] {
        let typed = base.trimmingCharacters(in: .whitespacesAndNewlines)
        let query = branches.contains { $0.name == typed } ? "" : typed
        return branches.ranked(matching: query).map(\.name)
    }

    /// Branches listed for a project the user has since left are dropped.
    public mutating func load(_ branches: [ListedBranch], defaultBase: String?, for project: ProjectID) {
        guard project == self.project else { return }
        self.branches = branches
        self.defaultBase = defaultBase
        if base.isEmpty { base = defaultBase ?? "" }
    }

    public mutating func editBase(_ text: String) {
        base = text
        failure = nil
    }

    /// Git refuses some characters in a branch, but a link must stay whole to be looked up.
    public static func accepted(_ text: String) -> String {
        JiraIssueInput.classify(text).isLink ? text : WorktreeName.typeable(text)
    }

    public mutating func select(_ segment: Segment) {
        self.segment = segment
    }

    /// More than one character at once is a paste, so a key typed by hand stays a name and is never looked up.
    public mutating func edit(_ text: String) {
        let kept = Self.accepted(text)
        let input = JiraIssueInput.classify(kept)
        let isPaste = kept.count - self.text.count > 1
        let isIssue = input.isLink || (isPaste && input != .name)
        if segment == .name, isIssue { segment = .smart }
        texts[segment] = kept
        failure = nil
        branchList = BranchList()
        guard segment == .smart else { return }
        smartSearch.isDismissed = false
        lookup = isIssue ? kept : nil
        smartNote = isIssue ? "Looking up the issue…" : nil
    }

    /// An answer for text the user has since changed is dropped.
    public mutating func resolve(_ looked: String, with result: Result<JiraIssueBranch, CommandError>) {
        guard lookup == looked else { return }
        lookup = nil
        switch result {
        case let .success(found):
            texts[.smart] = found.branch
            smartNote = found.summary ?? found.note
            smartSearch.picked = found.branch
        case let .failure(.invalidArguments(reason)):
            smartNote = reason
        case .failure(.unknown):
            smartNote = "the issue could not be looked up"
        }
    }

    public mutating func editBranchName(_ text: String) {
        branchName = WorktreeName.typeable(text)
        failure = nil
    }

    public mutating func startCreating() {
        isCreating = true
        failure = nil
    }

    public mutating func finish(note: String?) {
        isCreating = false
        createdNote = note
    }

    public mutating func fail(_ reason: String) {
        isCreating = false
        failure = reason
    }

    /// A bare key goes to the command, which names the worktree after it as typed when Jira cannot answer.
    private var hasIssue: Bool {
        if case .key = JiraIssueInput.classify(text) { return true }
        return !trimmedText.isEmpty && trimmedText == smartSearch.picked
    }

    private var trimmedText: String {
        text.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
