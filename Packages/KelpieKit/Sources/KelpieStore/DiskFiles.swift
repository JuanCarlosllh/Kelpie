import Foundation
import KelpieCore

public struct DiskFiles: FileChanging {
    public init() {}

    public func createFile(in folder: String) async throws(FileChangeError) -> String {
        let path = try freePath(in: folder) { FileNames.untitled(isFolder: false, isTaken: $0) }
        try attempt { try Data().write(to: URL(fileURLWithPath: path), options: .withoutOverwriting) }
        return path
    }

    public func createFolder(in folder: String) async throws(FileChangeError) -> String {
        let path = try freePath(in: folder) { FileNames.untitled(isFolder: true, isTaken: $0) }
        try attempt { try FileManager.default.createDirectory(atPath: path, withIntermediateDirectories: false) }
        return path
    }

    public func duplicate(_ path: String) async throws(FileChangeError) -> String {
        guard exists(path) else { throw .missing(path) }
        let name = (path as NSString).lastPathComponent
        let copy = try freePath(in: (path as NSString).deletingLastPathComponent) {
            FileNames.copy(of: name, isFolder: Folder.exists(path), isTaken: $0)
        }
        try attempt { try FileManager.default.copyItem(atPath: path, toPath: copy) }
        return copy
    }

    public func rename(_ path: String, to name: String) async throws(FileChangeError) -> String {
        guard exists(path) else { throw .missing(path) }
        let folder = (path as NSString).deletingLastPathComponent
        try FileNames.check(name) { exists(child(of: folder, $0)) && !isSameEntry(child(of: folder, $0), path) }
        let renamed = child(of: folder, name)
        if renamed != path {
            try attempt { try FileManager.default.moveItem(atPath: path, toPath: renamed) }
        }
        return renamed
    }

    public func move(_ paths: [String], into folder: String) async throws(FileChangeError) -> [String] {
        guard Folder.exists(folder) else { throw .missing(folder) }
        if let gone = paths.first(where: { !exists($0) }) { throw .missing(gone) }
        let destinations = paths.map { child(of: folder, ($0 as NSString).lastPathComponent) }
        var names: Set<String> = []
        for destination in destinations {
            let name = (destination as NSString).lastPathComponent
            guard !exists(destination), names.insert(name.lowercased()).inserted else { throw .nameTaken(name) }
        }
        var moved: [String] = []
        for (path, destination) in zip(paths, destinations) {
            do {
                try FileManager.default.moveItem(atPath: path, toPath: destination)
            } catch {
                throw moved.isEmpty ? .failed(error.localizedDescription) : .partlyMoved(moved, reason: error.localizedDescription)
            }
            moved.append(destination)
        }
        return moved
    }

    @discardableResult
    public func trash(_ path: String) async throws(FileChangeError) -> String? {
        guard exists(path) else { throw .missing(path) }
        var trashed: NSURL?
        try attempt { try FileManager.default.trashItem(at: URL(fileURLWithPath: path), resultingItemURL: &trashed) }
        return trashed?.path
    }

    private func freePath(in folder: String, naming: ((String) -> Bool) -> String) throws(FileChangeError) -> String {
        guard Folder.exists(folder) else { throw .missing(folder) }
        return child(of: folder, naming { exists(child(of: folder, $0)) })
    }

    private func child(of folder: String, _ name: String) -> String {
        (folder as NSString).appendingPathComponent(name)
    }

    private func exists(_ path: String) -> Bool {
        FilePaths.entryExists(path)
    }

    /// On a case-insensitive volume a name that differs only in case is the same entry.
    private func isSameEntry(_ first: String, _ second: String) -> Bool {
        let identifier = { (path: String) in
            try? URL(fileURLWithPath: path).resourceValues(forKeys: [.fileResourceIdentifierKey]).fileResourceIdentifier as? NSObject
        }
        guard let one = identifier(first), let other = identifier(second) else { return false }
        return one.isEqual(other)
    }

    private func attempt(_ change: () throws -> Void) throws(FileChangeError) {
        do {
            try change()
        } catch {
            throw .failed(error.localizedDescription)
        }
    }
}
