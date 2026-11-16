/// What Branch holds of its suggestion list. The branches themselves are the ones Start from suggests.
struct BranchList: Equatable, Sendable {
    var highlighted = 0
    var isOpen = false
}

public extension WorktreeForm {
    var isStartFromEnabled: Bool {
        segment != .branch
    }

    var isBranchNameEnabled: Bool {
        segment != .branch
    }

    /// Every branch newest first while the field is empty, and none while the list is closed.
    var branchSuggestions: [ListedBranch] {
        guard segment == .branch, branchList.isOpen else { return [] }
        return branches.mergedWithOrigin().ranked(matching: text.trimmingCharacters(in: .whitespacesAndNewlines))
    }

    var highlightedBranch: Int? {
        let count = branchSuggestions.count
        return count == 0 ? nil : min(branchList.highlighted, count - 1)
    }

    /// The listed branch the text names, unless another worktree has it checked out.
    /// `origin/NAME` names a local `NAME`, because the command opens the local branch.
    var existingBranch: ListedBranch? {
        let name = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let local = name.hasPrefix("origin/") ? String(name.dropFirst("origin/".count)) : nil
        return branches.mergedWithOrigin().first { ($0.name == name || ($0.location != .origin && $0.name == local)) && $0.worktreePath == nil }
    }

    mutating func pick(_ branch: ListedBranch) {
        guard segment == .branch, branch.worktreePath == nil else { return }
        edit(branch.name)
        branchList.isOpen = false
    }

    /// Down opens a closed list, as in a combo box.
    internal mutating func moveBranchHighlight(by step: Int) -> Bool {
        if !branchList.isOpen {
            guard step > 0, !branches.isEmpty else { return false }
            branchList = BranchList(isOpen: true)
            return true
        }
        guard let highlighted = highlightedBranch else { return false }
        branchList.highlighted = min(max(highlighted + step, 0), branchSuggestions.count - 1)
        return true
    }

    /// An unavailable row still takes Return, so Return never creates past the open list.
    internal mutating func pickHighlightedBranch() -> Bool {
        guard let index = highlightedBranch else { return false }
        pick(branchSuggestions[index])
        return true
    }

    internal mutating func dismissBranchSuggestions() -> Bool {
        guard !branchSuggestions.isEmpty else { return false }
        branchList.isOpen = false
        return true
    }
}
