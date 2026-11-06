import Foundation
import KelpieCore

/// `extensions.json` beside `packages/<id>/<version>`, where a version is a folder or `<version>.zip` or `<version>.crx`.
@MainActor
public final class ExtensionFile: ExtensionStoring {
    public static let environmentKey = "KELPIE_EXTENSIONS"
    nonisolated static let packageLimit = 64 << 20
    nonisolated static let entryLimit = 10000

    public nonisolated let folder: URL
    private var readOnly = false

    public init(folder: URL) {
        self.folder = folder
    }

    public static func resolve(environment: [String: String], home: String, variant: String) -> ExtensionFile {
        if let override = environment[environmentKey], !override.isEmpty {
            return ExtensionFile(folder: URL(fileURLWithPath: override, isDirectory: true))
        }
        return ExtensionFile(folder: URL(fileURLWithPath: "\(home)/Library/Application Support/Kelpie/extensions-\(variant)", isDirectory: true))
    }

    public nonisolated var url: URL {
        folder.appending(path: "extensions.json")
    }

    private nonisolated var packages: URL {
        folder.appending(path: "packages", directoryHint: .isDirectory)
    }

    public func load() -> InstalledExtensions {
        guard FileManager.default.fileExists(atPath: url.path) else { return InstalledExtensions() }
        do {
            return try JSONDecoder().decode(InstalledExtensions.self, from: Data(contentsOf: url))
        } catch {
            moveAside(after: error)
            return InstalledExtensions()
        }
    }

    public func save(_ installed: InstalledExtensions) throws(ExtensionStoreError) {
        guard !readOnly else { throw .readOnly }
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.sortedKeys, .prettyPrinted]
            try encoder.encode(installed).write(to: url, options: .atomic)
        } catch {
            let path = url.path
            Log.extensions.error("extension list not saved to \(path, privacy: .private): \(String(describing: error), privacy: .private)")
            throw .saveFailed
        }
    }

    public func reconcile() -> InstalledExtensions {
        let loaded = load()
        // Without a readable list the packages may belong to one moved aside, which the user can still put back.
        guard !readOnly, FileManager.default.fileExists(atPath: url.path) else { return loaded }
        var installed = loaded
        installed.extensions = loaded.extensions.compactMap { entry in
            guard package(id: entry.id, version: entry.version) != nil else {
                Log.extensions.error("extension \(entry.id, privacy: .public) dropped, its package is gone")
                return nil
            }
            var entry = entry
            if let pending = entry.pendingUpdate, package(id: entry.id, version: pending.version) == nil {
                entry.pendingUpdate = nil
            }
            return entry
        }
        for parent in contents(of: packages) {
            guard let entry = installed.extensions.first(where: { $0.id == parent.lastPathComponent }) else {
                remove(parent)
                continue
            }
            let used = Set([entry.version, entry.pendingUpdate?.version].compactMap(\.self).flatMap(Self.names(of:)))
            contents(of: parent).filter { !used.contains($0.lastPathComponent) }.forEach(remove)
        }
        if installed != loaded {
            do { try save(installed) } catch { Log.extensions.error("reconciled extension list not saved: \(error.description, privacy: .public)") }
        }
        return installed
    }

    public nonisolated func copyPackage(from source: URL, id: String, version: String) throws(ExtensionStoreError) -> URL {
        guard ExtensionID.isValid(id) else { throw .badID }
        guard InstalledExtension.isValidVersion(version) else { throw .badVersion }
        let source = source.resolvingSymlinksInPath()
        let destination = try packages.appending(path: id).appending(path: Self.packageName(of: source, version: version))
        try Self.measure(source)
        let staging = destination.deletingLastPathComponent().appending(path: ".incoming-\(UUID().uuidString)")
        do {
            try FileManager.default.createDirectory(at: staging.deletingLastPathComponent(), withIntermediateDirectories: true)
            try FileManager.default.copyItem(at: source, to: staging)
            // A link added after the first look must not reach WebKit either.
            try Self.measure(staging)
            if FileManager.default.fileExists(atPath: destination.path) {
                _ = try FileManager.default.replaceItemAt(destination, withItemAt: staging)
            } else {
                try FileManager.default.moveItem(at: staging, to: destination)
            }
            Self.names(of: version).filter { $0 != destination.lastPathComponent }
                .forEach { remove(destination.deletingLastPathComponent().appending(path: $0)) }
            return destination
        } catch {
            remove(staging)
            if let refusal = error as? ExtensionStoreError { throw refusal }
            Log.extensions.error("extension \(id, privacy: .public) not copied: \(String(describing: error), privacy: .private)")
            throw .copyFailed
        }
    }

    public nonisolated func package(id: String, version: String) -> URL? {
        guard ExtensionID.isValid(id), InstalledExtension.isValidVersion(version) else { return nil }
        let parent = packages.appending(path: id)
        return Self.names(of: version).map { parent.appending(path: $0) }.first { FileManager.default.fileExists(atPath: $0.path) }
    }

    public nonisolated func removePackages(of id: String) {
        guard ExtensionID.isValid(id) else { return }
        remove(packages.appending(path: id))
    }

    /// A version is a folder or one archive, and a copy of one kind removes the others.
    private nonisolated static func names(of version: String) -> [String] {
        [version, "\(version).crx", "\(version).zip"]
    }

    private nonisolated static func packageName(of source: URL, version: String) throws(ExtensionStoreError) -> String {
        var isFolder: ObjCBool = false
        guard FileManager.default.fileExists(atPath: source.path, isDirectory: &isFolder) else { throw .notAPackage }
        if isFolder.boolValue { return version }
        let archive = source.pathExtension.lowercased()
        guard ["zip", "crx"].contains(archive) else { throw .notAPackage }
        return "\(version).\(archive)"
    }

    private nonisolated static func measure(_ root: URL) throws(ExtensionStoreError) {
        let keys: Set<URLResourceKey> = [.isSymbolicLinkKey, .isRegularFileKey, .isDirectoryKey, .fileSizeKey]
        let walker = FileManager.default.enumerator(at: root, includingPropertiesForKeys: Array(keys))
        var next: URL? = root
        var total = 0
        var count = 0
        while let item = next {
            count += 1
            guard count <= entryLimit else { throw .tooLarge }
            guard let values = try? item.resourceValues(forKeys: keys), values.isSymbolicLink != true else { throw .holdsLink }
            if values.isDirectory != true {
                guard values.isRegularFile == true else { throw .holdsLink }
                total += values.fileSize ?? 0
                guard total <= packageLimit else { throw .tooLarge }
            }
            next = walker?.nextObject() as? URL
        }
    }

    private nonisolated func contents(of folder: URL) -> [URL] {
        (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
    }

    private nonisolated func remove(_ item: URL) {
        do {
            try FileManager.default.removeItem(at: item)
        } catch CocoaError.fileNoSuchFile {
        } catch {
            Log.extensions.error("extension package not removed: \(String(describing: error), privacy: .private)")
        }
    }

    private func moveAside(after error: any Error) {
        let aside = url.appendingPathExtension("corrupt-\(Int(Date().timeIntervalSince1970))")
        do {
            try FileManager.default.moveItem(at: url, to: aside)
            Log.extensions.fault("unreadable extension list moved to \(aside.path, privacy: .private): \(String(describing: error), privacy: .private)")
        } catch {
            readOnly = true
            Log.extensions.fault("unreadable extension list could not be moved, saving is off: \(String(describing: error), privacy: .private)")
        }
    }
}
