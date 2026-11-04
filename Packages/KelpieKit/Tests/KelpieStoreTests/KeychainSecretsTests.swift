import Foundation
import KelpieCore
@testable import KelpieStore
import Security
import Testing

private let hasLoginKeychain = FileManager.default.fileExists(atPath: NSHomeDirectory() + "/Library/Keychains/login.keychain-db")

@Suite(.enabled(if: hasLoginKeychain))
struct KeychainSecretsTests {
    private let secrets = KeychainSecrets(service: "dev.kelpie.jira.tests.\(UUID().uuidString)", label: "Kelpie test")

    @Test func missingItemReadsNilAndIsNotContained() async throws {
        #expect(try await secrets.read("missing") == nil)
        #expect(!secrets.contains("missing"))
    }

    @Test func savedSecretReadsBackAndIsContained() async throws {
        defer { try? secrets.delete("a") }
        try secrets.save("token-1", for: "a")
        #expect(try await secrets.read("a") == "token-1")
        #expect(secrets.contains("a"))
    }

    @Test func savingAgainReplacesInsteadOfFailingAsDuplicate() async throws {
        defer { try? secrets.delete("a") }
        try secrets.save("old", for: "a")
        try secrets.save("new", for: "a")
        #expect(try await secrets.read("a") == "new")
    }

    @Test func deleteRemovesTheItemAndASecondDeleteSucceeds() async throws {
        try secrets.save("token", for: "a")
        try secrets.delete("a")
        #expect(!secrets.contains("a"))
        #expect(try await secrets.read("a") == nil)
        try secrets.delete("a")
    }

    @Test func accountsInOneServiceStayApart() async throws {
        defer {
            try? secrets.delete("a")
            try? secrets.delete("b")
        }
        try secrets.save("one", for: "a")
        try secrets.save("two", for: "b")
        try secrets.delete("a")
        #expect(try await secrets.read("b") == "two")
        #expect(try await secrets.read("a") == nil)
    }

    @Test func nonAsciiSecretRoundTrips() async throws {
        defer { try? secrets.delete("a") }
        let secret = "tökén-日本語-🔑"
        try secrets.save(secret, for: "a")
        #expect(try await secrets.read("a") == secret)
    }
}

private func uniqueService() -> String { "dev.kelpie.test.attack.\(UUID().uuidString)" }

private func rawAdd(service: String, account: String, bytes: Data) -> OSStatus {
    SecItemAdd([
        kSecClass: kSecClassGenericPassword,
        kSecAttrService: service,
        kSecAttrAccount: account,
        kSecValueData: bytes,
    ] as CFDictionary, nil)
}

private func storedLabel(service: String, account: String) -> String? {
    var item: CFTypeRef?
    let status = SecItemCopyMatching([
        kSecClass: kSecClassGenericPassword,
        kSecAttrService: service,
        kSecAttrAccount: account,
        kSecReturnAttributes: true,
        kSecMatchLimit: kSecMatchLimitOne,
    ] as CFDictionary, &item)
    guard status == errSecSuccess, let attributes = item as? [String: Any] else { return nil }
    return attributes[kSecAttrLabel as String] as? String
}

@Suite(.enabled(if: hasLoginKeychain))
struct KeychainSecretsEdgeTests {
    @Test("Catches: delete or replace without the service in the query hitting another service's item of the same account")
    func servicesAreIsolated() async throws {
        let first = KeychainSecrets(service: uniqueService())
        let second = KeychainSecrets(service: uniqueService())
        defer { try? first.delete("me@x.com"); try? second.delete("me@x.com") }

        try first.save("one", for: "me@x.com")
        try second.save("two", for: "me@x.com")
        try first.save("one-b", for: "me@x.com")
        try first.delete("me@x.com")

        #expect(first.contains("me@x.com") == false)
        #expect(try await second.read("me@x.com") == "two")
        #expect(second.contains("me@x.com"))
    }

    @Test("Catches: account match by prefix or substring so deleting one account removes another")
    func accountsAreIsolated() async throws {
        let store = KeychainSecrets(service: uniqueService())
        defer { for account in ["al", "alice", "ALICE"] { try? store.delete(account) } }

        try store.save("s-al", for: "al")
        try store.save("s-alice", for: "alice")
        try store.delete("al")

        #expect(store.contains("al") == false)
        #expect(try await store.read("alice") == "s-alice")
        #expect(try await store.read("al") == nil)
    }

    @Test("Catches: replace adding a second item so one delete leaves the old token readable")
    func replaceLeavesOneItem() async throws {
        let store = KeychainSecrets(service: uniqueService())
        defer { try? store.delete("me@x.com") }

        try store.save("old", for: "me@x.com")
        try store.save("new", for: "me@x.com")
        #expect(try await store.read("me@x.com") == "new")
        try store.delete("me@x.com")

        #expect(store.contains("me@x.com") == false)
        #expect(try await store.read("me@x.com") == nil)
    }

    @Test("Catches: an empty token saved as an item that makes hasToken true while reading back as nothing")
    func emptySecretDoesNotFakeAToken() async throws {
        let store = KeychainSecrets(service: uniqueService())
        defer { try? store.delete("me@x.com") }

        var saveError: SecretError?
        do { try store.save("", for: "me@x.com") } catch { saveError = error }

        if saveError == nil {
            let value = try await store.read("me@x.com")
            #expect(
                store.contains("me@x.com") == (value != nil && value?.isEmpty == false),
                "contains is \(store.contains("me@x.com")) but read gave \(String(describing: value))",
            )
        }
    }

    @Test("Catches: an empty account colliding with or matching every account of the service")
    func emptyAccountDoesNotMatchOthers() async throws {
        let store = KeychainSecrets(service: uniqueService())
        defer { try? store.delete("real@x.com"); try? store.delete("") }

        try store.save("real", for: "real@x.com")

        #expect(store.contains("") == false)
        #expect(try await store.read("") == nil)
        try store.delete("")
        #expect(try await store.read("real@x.com") == "real")
    }

    @Test(
        "Catches: lossy encoding of unusual tokens and accounts",
        arguments: ["tok\nline2\n", "  padded  ", "emoji 🔑 ünï", "nul\0inside", String(repeating: "x", count: 8192)],
    )
    func secretRoundTrips(secret: String) async throws {
        let store = KeychainSecrets(service: uniqueService())
        let account = "uni+tag@häst.example.com"
        defer { try? store.delete(account) }

        try store.save(secret, for: account)

        #expect(try await store.read(account) == secret)
    }

    @Test("Catches: data another app stored that is not UTF-8 reading as nil or garbage instead of an error")
    func foreignBytesAreAnError() async throws {
        let service = uniqueService()
        let store = KeychainSecrets(service: service)
        defer { try? store.delete("me@x.com") }
        #expect(rawAdd(service: service, account: "me@x.com", bytes: Data([0xFF, 0xFE, 0xC0, 0x80])) == errSecSuccess)

        await #expect(throws: SecretError.self) { _ = try await store.read("me@x.com") }
        #expect(store.contains("me@x.com"))
    }

    @Test("Catches: a status or account leaking through the error text shown in settings")
    func errorTextHoldsNoAccountOrSecret() {
        for error in [SecretError.denied, .cancelled, .failed(-25300)] {
            let text = String(describing: error)
            #expect(text.contains("@") == false)
            #expect(text.contains("token") || text.contains("Keychain"))
        }
        #expect(SecretError.failed(1) != SecretError.failed(2))
    }

    @Test("Catches: the label missing on create, or rewritten on replace")
    func labelSetOnCreateOnly() throws {
        let service = uniqueService()
        let store = KeychainSecrets(service: service, label: "Kelpie test label")
        defer { try? store.delete("me@x.com") }

        try store.save("a", for: "me@x.com")
        #expect(storedLabel(service: service, account: "me@x.com") == "Kelpie test label")
        try store.save("b", for: "me@x.com")
        #expect(storedLabel(service: service, account: "me@x.com") == "Kelpie test label")
    }

    @Test("Catches: concurrent reads through detached tasks returning wrong or mixed results")
    func concurrentReadsAgree() async throws {
        let store = KeychainSecrets(service: uniqueService())
        defer { try? store.delete("me@x.com") }
        try store.save("shared", for: "me@x.com")

        let results = await withTaskGroup(of: String?.self) { group in
            for index in 0 ..< 40 {
                group.addTask { try? await store.read(index.isMultiple(of: 2) ? "me@x.com" : "missing@x.com") }
            }
            return await group.reduce(into: [String?]()) { $0.append($1) }
        }

        #expect(results.filter { $0 == "shared" }.count == 20)
        #expect(results.filter { $0 == nil }.count == 20)
    }
}

struct KeychainStatusTests {
    // Catches: a cancelled prompt or a refused access reads as a generic failure, so the settings row cannot say why
    @Test(
        "Keychain statuses map to the reason the settings row shows",
        arguments: [
            (errSecUserCanceled, SecretError.cancelled),
            (errSecAuthFailed, .denied),
            (errSecInteractionNotAllowed, .denied),
            (errSecDuplicateItem, .failed(errSecDuplicateItem)),
        ],
    )
    func statusMapsToReason(status: OSStatus, expected: SecretError) {
        #expect(KeychainSecrets.error(for: status) == expected)
    }
}
