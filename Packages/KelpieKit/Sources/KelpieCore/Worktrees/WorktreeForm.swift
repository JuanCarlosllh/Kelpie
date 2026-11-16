/// What the New Worktree sheet holds. It sends `worktree.create` its arguments.
public struct WorktreeForm: Equatable, Sendable {
    public enum Segment: String, CaseIterable, Sendable {
        case smart
        case name
    }

    public var project: ProjectID
    public private(set) var segment: Segment
    /// The Smart text that waits for the tracker's answer.
    public private(set) var lookup: String?
    public private(set) var isCreating = false
    /// Why the last creation failed.
    public private(set) var failure: String?
    /// Overrides the branch the source gives, and stays empty to keep it.
    public private(set) var branchName = ""
    private var texts: [Segment: String] = [:]
    var smartNote: String?
    var smartSearch = SmartSearch()

    public init(project: ProjectID, hasTracker: Bool, lastSegment: Segment? = nil) {
        self.project = project
        segment = lastSegment ?? (hasTracker ? .smart : .name)
    }

    public var text: String {
        texts[segment, default: ""]
    }

    /// The issue summary, why the issue could not be found, or a lookup in progress.
    public var note: String? {
        segment == .smart ? smartNote ?? smartSearch.problem?.description : nil
    }

    public var canCreate: Bool {
        !isCreating && !trimmedText.isEmpty && !JiraIssueInput.classify(text).isLink
    }

    public var arguments: [String: String] {
        let source = segment == .smart && JiraIssueInput.classify(trimmedText) != .name ? "issue" : "name"
        var arguments = ["project": String(project.rawValue), source: trimmedText]
        let branch = branchName.trimmingCharacters(in: .whitespacesAndNewlines)
        if !branch.isEmpty { arguments["branch"] = branch }
        return arguments
    }

    /// A key sent as an issue gets its slug from the tracker only on creation.
    public var branchNamePlaceholder: String {
        switch JiraIssueInput.classify(trimmedText) {
        case let .key(key) where segment == .smart: "\(key)/…"
        case .link: "From the issue"
        case .key, .name: (try? WorktreeName(trimmedText))?.branch ?? (segment == .smart ? "From the issue" : "Same as the name")
        }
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

    public mutating func fail(_ reason: String) {
        isCreating = false
        failure = reason
    }

    private var trimmedText: String {
        text.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
