import Foundation

public enum FileNames {
    public static func untitled(isFolder: Bool, isTaken: (String) -> Bool) -> String {
        firstFree(isTaken) { number in
            let base = isFolder ? "untitled folder" : "untitled"
            return number == 1 ? base : "\(base) \(number)"
        }
    }

    public static func copy(of name: String, isFolder: Bool, isTaken: (String) -> Bool) -> String {
        let fileExtension = isFolder ? "" : (name as NSString).pathExtension
        let stem = fileExtension.isEmpty ? name : (name as NSString).deletingPathExtension
        let original = stem.replacing(/^(?<original>.+) copy( \d+)?$/) { $0.output.original }
        let suffix = fileExtension.isEmpty ? "" : ".\(fileExtension)"
        return firstFree(isTaken) { number in
            number == 1 ? "\(original) copy\(suffix)" : "\(original) copy \(number)\(suffix)"
        }
    }

    public static func check(_ name: String, isTaken: (String) -> Bool) throws(FileChangeError) {
        if name.trimmingCharacters(in: .whitespaces).isEmpty { throw .emptyName }
        if name.contains("/") { throw .slashInName }
        if name == "." || name == ".." { throw .reservedName(name) }
        if isTaken(name) { throw .nameTaken(name) }
    }

    private static func firstFree(_ isTaken: (String) -> Bool, naming: (Int) -> String) -> String {
        var number = 1
        while isTaken(naming(number)) {
            number += 1
        }
        return naming(number)
    }
}
