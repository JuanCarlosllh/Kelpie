import Foundation
import KelpieCore
import WebKit

extension ExtensionHost {
    /// A check at launch, then one each hour, which asks the store only once the last check is a day old.
    public func startUpdates() {
        updates?.cancel()
        updates = Task { [weak self] in
            while !Task.isCancelled, let host = self {
                do {
                    try await host.checkForUpdates()
                } catch {
                    Log.extensions.error("extension update check failed: \(String(describing: error), privacy: .public)")
                }
                try? await Task.sleep(for: .seconds(3600))
            }
        }
    }

    func update(_ request: ExtensionUpdateRequest) async throws {
        if let id = request.approve {
            try await approveUpdate(id)
        } else {
            try await checkForUpdates(force: true)
        }
    }

    /// Asks once for every store extension that is on, so a folder, a disabled extension or one waiting for approval is never asked.
    func checkForUpdates(now: Date = Date(), force: Bool = false) async throws {
        let list = file.load()
        guard force || ExtensionUpdateRules.isDue(lastChecked: list.lastChecked, now: now) else { return }
        let due = list.extensions.filter { $0.source == .store && $0.enabled && $0.pendingUpdate == nil }
        guard !due.isEmpty else { return }
        let answers = try await downloads.checks(for: due.map { ($0.id, $0.version) })
        try commit { $0.lastChecked = now }
        for entry in due {
            guard case let .available(version, package, size, sha256) = answers[entry.id], ExtensionUpdateRules.isNewer(version, than: entry.version)
            else { continue }
            do {
                try await update(entry, to: version, from: package, size: size, sha256: sha256)
            } catch {
                Log.extensions.error("extension \(entry.id, privacy: .public) not updated: \(String(describing: error), privacy: .public)")
            }
        }
    }

    /// The update the user approves gets every grant it asks for, as an install does.
    func approveUpdate(_ id: String) async throws {
        guard let entry = file.load().extensions.first(where: { $0.id == id }) else { throw ExtensionHostError.unknown }
        guard let pending = entry.pendingUpdate, let package = file.package(id: id, version: pending.version) else {
            throw ExtensionHostError.noUpdate
        }
        guard installing.insert(id).inserted else { throw ExtensionHostError.busy }
        defer { installing.remove(id) }
        try await install(from: package, id: id, origin: entry.source, expecting: pending.version, replacing: entry)
    }

    /// The new package keeps the id, so its storage stays. One that asks for more than the saved grants waits, with the extension off.
    private func update(_ entry: InstalledExtension, to version: String, from package: URL, size: Int, sha256: String) async throws {
        guard installing.insert(entry.id).inserted else { throw ExtensionHostError.busy }
        defer { installing.remove(entry.id) }
        let staging = FileManager.default.temporaryDirectory.appending(path: "kelpie-update-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: staging) }
        let crx = try await downloads.download(entry.id, from: package, size: size, sha256: sha256, into: staging)
        let review = try await ExtensionReview(WKWebExtension(resourceBaseURL: crx))
        guard review.version == version else { throw ExtensionHostError.versionChanged }
        let added = Set(review.permissions + review.sites).subtracting(entry.permissions + entry.sites).sorted()
        guard added.isEmpty else { return try await wait(entry, for: crx, version: version, added: added) }
        let pages = await bridge.closePages(of: entry.id)
        do {
            try await install(from: crx, id: entry.id, origin: entry.source, expecting: version, replacing: entry)
        } catch {
            bridge.reopen(pages)
            throw error
        }
        bridge.reopen(pages)
    }

    private func wait(_ entry: InstalledExtension, for crx: URL, version: String, added: [String]) async throws {
        let file = file
        let id = entry.id
        _ = try await Task.detached { try file.copyPackage(from: crx, id: id, version: version) }.value
        guard file.load().extensions.first(where: { $0.id == id }) == entry else { throw stopped(id) }
        try commit { list in
            guard let index = list.extensions.firstIndex(where: { $0.id == id }) else { return }
            list.extensions[index].enabled = false
            list.extensions[index].pendingUpdate = .init(version: version, added: added)
        }
        await bridge.closePages(of: id)
        unload(id)
        Log.extensions.info("extension \(id, privacy: .public) is off until \(version, privacy: .public) is approved, which adds \(added, privacy: .public)")
    }
}
