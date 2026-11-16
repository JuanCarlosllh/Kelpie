import Foundation

/// What Checkout holds: the chosen folders and the base's folders read so far for suggestions.
struct SparseChoice: Equatable, Sendable {
    var isSelected = false
    var folders: [String] = []
}

public extension WorktreeForm {
    enum Checkout: CaseIterable, Sendable {
        case full
        case selectedFolders
    }

    var checkout: Checkout {
        sparse.isSelected ? .selectedFolders : .full
    }

    var folders: [String] {
        sparse.folders
    }

    mutating func selectCheckout(_ checkout: Checkout) {
        sparse.isSelected = checkout == .selectedFolders
        failure = nil
    }

    mutating func editFolders(_ tokens: [String]) {
        var folders: [String] = []
        for token in tokens {
            let folder = Self.folder(token)
            if !folder.isEmpty, !folders.contains(folder) { folders.append(folder) }
        }
        sparse.folders = folders
        failure = nil
    }
}

extension WorktreeForm {
    /// Full Checkout keeps the folders, so switching back to Only Selected Folders restores them.
    var sparseArgument: String? {
        sparse.isSelected ? sparse.folders.joined(separator: "\n") : nil
    }

    var hasCheckoutToCreate: Bool {
        !sparse.isSelected || !sparse.folders.isEmpty
    }

    static func folder(_ typed: String) -> String {
        typed.trimmingCharacters(in: .whitespaces).trimmingCharacters(in: CharacterSet(charactersIn: "/"))
    }
}
