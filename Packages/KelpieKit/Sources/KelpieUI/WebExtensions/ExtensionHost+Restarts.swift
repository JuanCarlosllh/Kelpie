import Foundation
import KelpieCore
import WebKit

extension ExtensionHost {
    /// Right after an unload WebKit sometimes fails to start the background of the next load, and a load a second later works.
    /// So a running extension whose background failed loads again, a few times, and `state` keeps the error if none works.
    func restartIfBackgroundFailed(_ object: ObjectIdentifier?) {
        guard let (id, context) = contexts.first(where: { ObjectIdentifier($0.value) == object }),
              context.errors.contains(where: Self.isBackgroundFailure), restarts[id, default: 0] < 3, installing.insert(id).inserted
        else { return }
        restarts[id, default: 0] += 1
        Log.extensions.error("extension \(id, privacy: .public) background did not start, loading it again")
        Task { [weak self] in
            try? await Task.sleep(for: .seconds(1))
            guard let self else { return }
            defer { installing.remove(id) }
            guard contexts[id] === context, let entry = file.load().extensions.first(where: { $0.id == id && $0.enabled }) else { return }
            let pages = await bridge.closePages(of: id)
            unload(id)
            do {
                try await loadSaved(entry)
                bridge.reopen(pages)
            } catch {
                Log.extensions.error("extension \(id, privacy: .public) not loaded again: \(String(describing: error), privacy: .public)")
            }
        }
    }

    private static func isBackgroundFailure(_ error: any Error) -> Bool {
        let error = error as NSError
        return error.domain == WKWebExtensionContext.errorDomain && error.code == WKWebExtensionContext.Error.backgroundContentFailedToLoad.rawValue
    }
}
