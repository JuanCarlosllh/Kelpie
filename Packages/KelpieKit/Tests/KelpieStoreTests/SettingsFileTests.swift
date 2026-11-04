import Foundation
import KelpieCore
import KelpieStore
import Testing

@MainActor
struct SettingsFileTests {
    private let folder: URL
    private let url: URL
    private let values = SettingValues(stored: [
        "terminal.font-size": .number(14),
        "terminal.cursor-style": .string("bar"),
        "terminal.copy-on-select": .bool(true),
    ])

    init() throws {
        folder = try FileManager.default.url(
            for: .itemReplacementDirectory, in: .userDomainMask, appropriateFor: URL(fileURLWithPath: NSTemporaryDirectory()), create: true,
        )
        url = folder.appendingPathComponent("Kelpie/settings.json")
    }

    private func write(_ text: String) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(text.utf8).write(to: url)
    }

    private func asides() throws -> [String] {
        try FileManager.default.contentsOfDirectory(atPath: url.deletingLastPathComponent().path)
            .filter { $0.hasPrefix("settings.json.corrupt-") }
    }

    @Test func valuesSurviveARelaunch() throws {
        try SettingsFile(url: url).save(values)

        #expect(SettingsFile(url: url).load() == values)
    }

    @Test func aFirstLaunchHasNoChangedSettings() {
        #expect(SettingsFile(url: url).load() == SettingValues())
    }

    @Test func theFileIsAFlatObjectFromKeyToValueSoAPersonCanReadIt() throws {
        try SettingsFile(url: url).save(values)

        let object = try #require(JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
        #expect(object["terminal.font-size"] as? Double == 14)
        #expect(object["terminal.cursor-style"] as? String == "bar")
        #expect(object["terminal.copy-on-select"] as? Bool == true)
    }

    @Test func valuesFromANewerBuildSurviveASaveFromThisOne() throws {
        try write(#"{"terminal.ligatures":true,"terminal.font-size":500}"#)
        let store = SettingsFile(url: url)

        try store.save(store.load().setting("terminal.cursor-style", to: "bar"))

        #expect(SettingsFile(url: url).load().stored == [
            "terminal.ligatures": .bool(true),
            "terminal.font-size": .number(500),
            "terminal.cursor-style": .string("bar"),
        ])
    }

    @Test func aCorruptFileIsKeptAsideSoTheUserCanRecoverIt() throws {
        try write("not json")

        #expect(SettingsFile(url: url).load() == SettingValues())

        let aside = try #require(asides().first)
        #expect(try String(contentsOf: url.deletingLastPathComponent().appendingPathComponent(aside), encoding: .utf8) == "not json")
        #expect(!FileManager.default.fileExists(atPath: url.path))
    }

    @Test func aCorruptFileThatCannotBeMovedIsNeverOverwritten() throws {
        let parent = url.deletingLastPathComponent()
        try write("not json")
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: parent.path)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: parent.path) }
        let store = SettingsFile(url: url)

        #expect(store.load() == SettingValues())
        #expect(throws: SettingsStoreError.readOnly) { try store.save(values) }
        #expect(try Data(contentsOf: url) == Data("not json".utf8))
    }

    @Test func aSaveThatCannotWriteFails() throws {
        let blocker = folder.appendingPathComponent("file")
        try Data().write(to: blocker)

        #expect(throws: SettingsStoreError.saveFailed) {
            try SettingsFile(url: blocker.appendingPathComponent("settings.json")).save(values)
        }
    }

    @Test func eachCheckoutAndVariantGetsItsOwnFile() {
        let home = "/Users/me"

        #expect(SettingsFile.resolve(environment: ["KELPIE_SETTINGS": "/tmp/s.json"], home: home, variant: "debug").url.path == "/tmp/s.json")
        #expect(
            SettingsFile.resolve(environment: ["KELPIE_SETTINGS": ""], home: home, variant: "debug").url.path
                == "/Users/me/Library/Application Support/Kelpie/settings-debug.json",
        )
        #expect(SettingsFile.resolve(environment: [:], home: home, variant: "release").url.lastPathComponent == "settings-release.json")
    }

    @Test func theGeneratedGhosttyFileSitsNextToTheSettingsFile() {
        #expect(SettingsFile(url: URL(fileURLWithPath: "/tmp/run/settings-debug.json")).ghosttyURL.path == "/tmp/run/settings-debug.ghostty")
    }

    // Catches: a token typed into the file is written back by the next save, or the save drops the keys of a newer build
    @Test func aSecretTypedIntoTheFileLeavesItAtTheNextSave() throws {
        try write(#"{"jira.token":"hand-typed-secret","terminal.ligatures":true,"terminal.font-size":14}"#)
        let store = SettingsFile(url: url)

        try store.save(store.load().setting("terminal.cursor-style", to: "bar"))

        let text = try String(contentsOf: url, encoding: .utf8)
        #expect(!text.contains("hand-typed-secret") && !text.contains("jira.token"))
        #expect(SettingsFile(url: url).load().stored.count == 3)
    }
}
