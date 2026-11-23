import CryptoKit
import Darwin
import Foundation

/// The files `scripts/run.sh` passes, so a debug app opened by login, the Dock or Finder uses its checkout's state too.
public enum CheckoutEnvironment {
    static let bundleSuffix = "/build/DerivedData/Build/Products/Debug/Kelpie.app"

    /// The hash is that of `scripts/socket-path.sh`: SHA-1 of the physical checkout path, first 8 hex digits.
    public static func defaults(bundle: URL, home: String) -> [String: String] {
        let path = bundle.standardizedFileURL.path
        guard path.hasSuffix(bundleSuffix) else { return [:] }
        let root = physical(String(path.dropLast(bundleSuffix.count)))
        let hash = Insecure.SHA1.hash(data: Data(root.utf8)).prefix(4).map { String(format: "%02x", $0) }.joined()
        let base = "\(home)/Library/Application Support/Kelpie/debug-\(hash)"
        return [
            "KELPIE_SOCKET": base + ".sock",
            "KELPIE_SESSIONS": base,
            "KELPIE_LAYOUT": base + "-layout.json",
            "KELPIE_PROJECTS": base + "-projects.json",
            "KELPIE_SETTINGS": base + "-settings.json",
            "KELPIE_THEMES": base + "-themes",
            "KELPIE_EXTENSIONS": base + "-extensions",
            "KELPIE_ORCHESTRATOR": base + "-orchestrator",
            "KELPIE_WORKERS": base + "-workers.json",
            "KELPIE_CONVERSATION_IMAGES": base + "-conversation-images",
        ]
    }

    /// An empty variable counts as unset, as it does in every resolver.
    public static func merged(_ given: [String: String], defaults: [String: String]) -> [String: String] {
        defaults.merging(given.filter { !$0.value.isEmpty }) { $1 }
    }

    /// `realpath`, as `pwd -P`, because URL's own resolution drops the `/private` of `/private/tmp`.
    private static func physical(_ path: String) -> String {
        guard let resolved = realpath(path, nil) else { return path }
        defer { free(resolved) }
        return String(cString: resolved)
    }
}
