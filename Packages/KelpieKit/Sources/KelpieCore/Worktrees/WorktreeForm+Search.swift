/// What Smart holds of the tracker's search. The suggestions arrive from the tracker; the form only keeps them.
struct SmartSearch: Equatable, Sendable {
    var suggestions: [IssueSuggestion] = []
    var highlighted: Int?
    var answered: String?
    var problem: IssueError?
    var picked: String?
    var isDismissed = false
}

public extension WorktreeForm {
    static let shortestSearch = 2

    /// Words or a key typed in Smart; nil for a link, which is looked up instead, and for the branch of a picked issue.
    var searchQuery: String? {
        guard segment == .smart, lookup == nil else { return nil }
        let query = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard query.count >= Self.shortestSearch, !JiraIssueInput.classify(query).isLink, query != smartSearch.picked else { return nil }
        return query
    }

    var isSearching: Bool {
        searchQuery.map { $0 != smartSearch.answered } ?? false
    }

    /// The last list stays while a newer search runs, so it does not flicker at each key.
    var suggestions: [IssueSuggestion] {
        searchQuery == nil || smartSearch.isDismissed ? [] : smartSearch.suggestions
    }

    var highlighted: Int? {
        suggestions.isEmpty ? nil : smartSearch.highlighted
    }

    /// The settings section whose button the note offers, when the tracker is not set up.
    var settingsSection: String? {
        note == smartSearch.problem?.description ? smartSearch.problem?.settings : nil
    }

    mutating func showSearch(_ result: Result<[IssueSuggestion], IssueError>, for query: String) {
        guard query == searchQuery else { return }
        smartSearch.answered = query
        switch result {
        case let .success(found):
            smartSearch.suggestions = found
            smartSearch.highlighted = found.isEmpty ? nil : 0
            smartSearch.problem = nil
        case let .failure(error):
            smartSearch.suggestions = []
            smartSearch.highlighted = nil
            smartSearch.problem = error
        }
    }

    /// False when no list shows, so the arrow moves the caret instead.
    mutating func moveHighlight(by step: Int) -> Bool {
        if segment == .branch { return moveBranchHighlight(by: step) }
        guard !suggestions.isEmpty else { return false }
        smartSearch.highlighted = min(max((highlighted ?? -1) + step, 0), suggestions.count - 1)
        return true
    }

    /// False when no list shows, so Return creates instead.
    mutating func pickHighlighted() -> Bool {
        if segment == .branch { return pickHighlightedBranch() }
        guard let index = highlighted else { return false }
        pick(suggestions[index])
        return true
    }

    mutating func pick(_ suggestion: IssueSuggestion) {
        edit(suggestion.branch)
        smartNote = suggestion.issue.title
        smartSearch.picked = suggestion.branch
        smartSearch.suggestions = []
        smartSearch.highlighted = nil
    }

    /// False when no list shows, so Escape cancels the sheet instead.
    mutating func dismissSuggestions() -> Bool {
        if segment == .branch { return dismissBranchSuggestions() }
        guard !suggestions.isEmpty else { return false }
        smartSearch.isDismissed = true
        return true
    }

    mutating func closeSuggestions() {
        branchList.isOpen = false
        smartSearch.isDismissed = true
    }

    mutating func trackerIsNotSetUp(_ reason: IssueError) {
        smartSearch.problem = reason
    }
}
