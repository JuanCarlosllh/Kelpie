import CryptoKit
import Foundation

/// The website data store of a checkout: `KELPIE_BROWSER_STORE`, else one derived from its sessions folder, else one per variant.
public enum BrowserStoreID {
    public static let environmentKey = "KELPIE_BROWSER_STORE"

    public static func resolve(environment: [String: String], variant: String) -> UUID {
        if let given = environment[environmentKey].flatMap(UUID.init(uuidString:)) { return given }
        let sessions = environment["KELPIE_SESSIONS"].flatMap { $0.isEmpty ? nil : $0 }
        return derived(from: "kelpie-browser:" + (sessions ?? variant))
    }

    private static func derived(from seed: String) -> UUID {
        var bytes = Array(SHA256.hash(data: Data(seed.utf8)).prefix(16))
        bytes[6] = bytes[6] & 0x0F | 0x50
        bytes[8] = bytes[8] & 0x3F | 0x80
        return UUID(uuid: (
            bytes[0], bytes[1], bytes[2], bytes[3], bytes[4], bytes[5], bytes[6], bytes[7],
            bytes[8], bytes[9], bytes[10], bytes[11], bytes[12], bytes[13], bytes[14], bytes[15],
        ))
    }
}
