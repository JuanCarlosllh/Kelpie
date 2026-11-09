import Foundation
import KelpieCore
import KelpieStore
@testable import KelpieUI
import Testing
import WebKit

/// The worker counts its starts and its install events in its storage, one change at a time, and shows both in its badge.
@MainActor
final class ExtensionReenableTests {
    private static let store = WKWebsiteDataStore(forIdentifier: UUID(uuidString: "6B656C70-6965-4000-8000-746573740001")!)
    private static let controller = UUID(uuidString: "6B656C70-6965-4000-8000-746573740004")!
    private static let worker = """
    let chain = Promise.resolve();
    function bump(key) {
      chain = chain.then(() => browser.storage.local.get(['starts', 'installs'])).then((v) => {
        const next = { starts: v.starts ?? 0, installs: v.installs ?? 0 };
        next[key] += 1;
        return browser.storage.local.set(next).then(() => browser.action.setBadgeText({ text: `${next.starts}/${next.installs}` }));
      });
    }
    browser.runtime.onInstalled.addListener(() => bump('installs'));
    bump('starts');
    """
    private let id = String((0 ..< 32).map { _ in "abcdefghijklmnop".randomElement() ?? "a" })
    private let root = FileManager.default.temporaryDirectory.appending(path: "kelpie-reenable-\(UUID().uuidString)")
    private let created = ContinuousClock.now
    private let host: ExtensionHost

    init() {
        // Storage outlives an unloaded context only in a persistent controller, as in the app.
        let file = ExtensionFile(folder: root.appending(path: "extensions"))
        host = ExtensionHost(file: file, configuration: .init(identifier: Self.controller), store: Self.store)
    }

    isolated deinit {
        host.controller.extensionContexts.forEach { try? host.controller.unload($0) }
        try? FileManager.default.removeItem(at: root)
    }

    private var badge: String? {
        host.buttons(for: nil).first?.badge
    }

    private func eventually(seconds: Int = 15, _ condition: () -> Bool) async -> Bool {
        for _ in 0 ..< seconds * 50 where !condition() {
            try? await Task.sleep(for: .milliseconds(20))
        }
        return condition()
    }

    private func installCounter() async throws {
        let source = root.appending(path: "counter")
        try FileManager.default.createDirectory(at: source, withIntermediateDirectories: true)
        let manifest = """
        {"manifest_version": 3, "name": "Install Counter", "version": "1.0", "permissions": ["storage"],
         "action": {}, "background": {"service_worker": "background.js"}}
        """
        try Data(manifest.utf8).write(to: source.appending(path: "manifest.json"))
        try Data(Self.worker.utf8).write(to: source.appending(path: "background.js"))
        try await host.install(from: source, id: id, origin: .store)
        try #require(await eventually { self.badge?.hasPrefix("1/") == true }, "badge \(badge ?? "none")")
    }

    @Test("Catches: a background that failed to start left dead, though a later load of the same package would run it")
    func aBackgroundThatFailedToStartLoadsAgain() async throws {
        try await installCounter()
        let script = try #require(host.file.package(id: id, version: "1.0")).appending(path: "background.js")
        let saved = try Data(contentsOf: script)
        try FileManager.default.removeItem(at: script)

        try await host.setEnabled(id, false)
        try await host.setEnabled(id, true)
        #expect(await eventually { self.host.errors(of: self.id).contains(where: Self.isBackgroundFailure) })
        try saved.write(to: script)

        #expect(await eventually { self.badge?.hasPrefix("2/") == true }, "badge \(badge ?? "none")")
        #expect(!host.errors(of: id).contains(where: Self.isBackgroundFailure))
    }

    @Test("Catches: a background that never starts loaded again without end")
    func aBrokenBackgroundIsLoadedAgainOnlyAFewTimes() async throws {
        try await installCounter()
        let script = try #require(host.file.package(id: id, version: "1.0")).appending(path: "background.js")
        try FileManager.default.removeItem(at: script)

        try await host.setEnabled(id, false)
        try await host.setEnabled(id, true)

        var loads: [WKWebExtensionContext] = []
        func watch(ticks: Int, until done: () -> Bool = { false }) async throws {
            for _ in 0 ..< ticks where !done() {
                if let context = host.contexts[id], !loads.contains(where: { $0 === context }) { loads.append(context) }
                try await Task.sleep(for: .milliseconds(20))
            }
        }
        try await watch(ticks: 1000) { loads.count >= 4 }
        try await watch(ticks: 150)

        #expect(loads.count == 4, "the re-enable and three tries")
        #expect(host.isLoaded(id))
        #expect(host.errors(of: id).contains(where: Self.isBackgroundFailure))
    }

    private static func isBackgroundFailure(_ error: any Error) -> Bool {
        let error = error as NSError
        return error.domain == WKWebExtensionContext.errorDomain && error.code == WKWebExtensionContext.Error.backgroundContentFailedToLoad.rawValue
    }

    @Test("Catches: a re-enable that fires install again, so an extension that sets its defaults on install resets the user's settings")
    func turningAnExtensionBackOnIsNoInstall() async throws {
        try await installCounter()
        let installs = badge?.split(separator: "/").last.map(String.init) ?? ""
        // WebKit treats its controller as just launched for 5 s and fires install at every later load; the app re-enables later.
        try await Task.sleep(until: created + .seconds(6))

        try await host.setEnabled(id, false)
        // Right after an unload WebKit sometimes fails to start the background again, which is another problem than this one.
        try await Task.sleep(for: .seconds(1))
        try await host.setEnabled(id, true)

        #expect(await eventually { self.badge?.hasPrefix("2/") == true }, "badge \(badge ?? "none")")
        _ = await eventually(seconds: 5) { self.badge != "2/\(installs)" }
        withKnownIssue("WebKit fires runtime.onInstalled with reason install at a re-enable, and Kelpie cannot tell it otherwise") {
            #expect(badge == "2/\(installs)")
        }
    }
}
