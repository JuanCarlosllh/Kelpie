import Foundation
import KelpieCore
import Security

public final class KeychainSecrets: SecretStoring {
    public static let jiraService = "dev.kelpie.jira"

    private let service: String
    private let label: String

    public init(service: String = KeychainSecrets.jiraService, label: String = "Kelpie Jira API token") {
        self.service = service
        self.label = label
    }

    public func read(_ account: String) async throws(SecretError) -> String? {
        let query = identity(account).merging([
            kSecReturnData: true,
            kSecMatchLimit: kSecMatchLimitOne,
        ]) { _, new in new }
        let outcome = await Task.detached { Self.copy(query) }.value
        return try interpret(outcome, account: account)
    }

    public func contains(_ account: String) -> Bool {
        let query = identity(account).merging([
            kSecReturnAttributes: true,
            kSecMatchLimit: kSecMatchLimitOne,
        ]) { _, new in new }
        var item: CFTypeRef?
        return SecItemCopyMatching(query as CFDictionary, &item) == errSecSuccess
    }

    public func save(_ secret: String, for account: String) throws(SecretError) {
        guard !secret.isEmpty else { return try delete(account) }
        let data = Data(secret.utf8)
        var status = SecItemUpdate(identity(account) as CFDictionary, [kSecValueData: data] as CFDictionary)
        if status == errSecItemNotFound {
            let item = identity(account).merging([
                kSecValueData: data,
                kSecAttrLabel: label,
            ]) { _, new in new }
            status = SecItemAdd(item as CFDictionary, nil)
        }
        try check(status, account: account)
    }

    public func delete(_ account: String) throws(SecretError) {
        let status = SecItemDelete(identity(account) as CFDictionary)
        if status != errSecItemNotFound { try check(status, account: account) }
    }

    private func identity(_ account: String) -> [CFString: Any] {
        [
            kSecClass: kSecClassGenericPassword,
            kSecAttrService: service,
            kSecAttrAccount: account,
        ]
    }

    private static func copy(_ query: [CFString: Any]) -> (status: OSStatus, data: Data?) {
        var item: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &item)
        return (status, item as? Data)
    }

    private func interpret(_ outcome: (status: OSStatus, data: Data?), account: String) throws(SecretError) -> String? {
        if outcome.status == errSecItemNotFound { return nil }
        try check(outcome.status, account: account)
        guard let data = outcome.data, let secret = String(data: data, encoding: .utf8) else {
            throw fail(errSecDecode, account: account)
        }
        return secret
    }

    private func check(_ status: OSStatus, account: String) throws(SecretError) {
        if status != errSecSuccess { throw fail(status, account: account) }
    }

    private func fail(_ status: OSStatus, account: String) -> SecretError {
        Log.settings.error("keychain status \(status, privacy: .public) for \(account, privacy: .private)")
        return Self.error(for: status)
    }

    static func error(for status: OSStatus) -> SecretError {
        switch status {
        case errSecUserCanceled: .cancelled
        case errSecAuthFailed, errSecInteractionNotAllowed: .denied
        default: .failed(status)
        }
    }
}
