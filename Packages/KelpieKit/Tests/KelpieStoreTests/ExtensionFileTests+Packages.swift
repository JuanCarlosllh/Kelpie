import Foundation
import KelpieCore
import KelpieStore
import Testing

/// What a package copy refuses, so nothing outside the extension's own regular files reaches WebKit.
extension ExtensionFileTests {
    @Test("Catches: a link to a private file copied into the package, where the extension can read it")
    func aFolderWithALinkIsRefused() throws {
        try FileManager.default.createSymbolicLink(at: source.appending(path: "keys"), withDestinationURL: URL(fileURLWithPath: "/etc/hosts"))

        #expect(throws: ExtensionStoreError.holdsLink) { try store.copyPackage(from: source, id: other, version: "1.0") }
        #expect(names(in: packages.appending(path: other)).isEmpty)
    }

    @Test("Catches: a walk that skips hidden or nested folders, so a link deep inside still reaches the package")
    func aLinkDeepInAHiddenFolderIsRefused() throws {
        let nested = source.appending(path: ".config/deep")
        try FileManager.default.createDirectory(at: nested, withIntermediateDirectories: true)
        try FileManager.default.createSymbolicLink(at: nested.appending(path: "keys"), withDestinationURL: URL(fileURLWithPath: "/etc/hosts"))

        #expect(throws: ExtensionStoreError.holdsLink) { try store.copyPackage(from: source, id: other, version: "1.0") }
        #expect(names(in: packages.appending(path: other)).isEmpty)
    }

    @Test("Catches: a folder of countless empty files copied, because only bytes count, or a limit off by one")
    func aFolderOfMoreThan10000EntriesIsRefused() throws {
        let many = source.appending(path: "many")
        try FileManager.default.createDirectory(at: many, withIntermediateDirectories: true)
        // With the folder itself, many/, manifest.json and content.js, this makes exactly 10,000 entries.
        for index in 0 ..< 9996 {
            #expect(FileManager.default.createFile(atPath: many.appending(path: "\(index)").path, contents: nil))
        }
        #expect(try store.copyPackage(from: source, id: other, version: "1.0").lastPathComponent == "1.0")

        #expect(FileManager.default.createFile(atPath: many.appending(path: "one-more").path, contents: nil))

        #expect(throws: ExtensionStoreError.tooLarge) { try store.copyPackage(from: source, id: other, version: "1.1") }
        #expect(names(in: packages.appending(path: other)) == ["1.0"])
    }

    @Test("Catches: an id or version that leaves the packages folder, so a remove deletes the whole extension folder")
    func onlyAnExtensionIdNamesPackages() throws {
        let kept = try store.copyPackage(from: source, id: other, version: "1.0")

        for id in ["..", ".", "", "../\(other)"] {
            store.removePackages(of: id)
            #expect(store.package(id: id, version: "1.0") == nil)
        }
        #expect(store.package(id: other, version: "../1.0") == nil)
        #expect(store.package(id: other, version: "../\(other)/1.0") == nil)
        #expect(store.package(id: "\(other)/../\(other)", version: "1.0") == nil)
        #expect(store.package(id: other, version: "1.0") == kept)
        #expect(FileManager.default.fileExists(atPath: kept.appending(path: "manifest.json").path))
    }

    @Test func aFolderWithAPipeIsRefused() throws {
        #expect(mkfifo(source.appending(path: "pipe").path, 0o600) == 0)

        #expect(throws: ExtensionStoreError.holdsLink) { try store.copyPackage(from: source, id: other, version: "1.0") }
        #expect(names(in: packages.appending(path: other)).isEmpty)
    }

    @Test("Catches: an extension of any size copied, or the limit counting only one file")
    func aPackageOver64MiBIsRefused() throws {
        let big = source.appending(path: "big.bin")
        #expect(FileManager.default.createFile(atPath: big.path, contents: nil))
        let handle = try FileHandle(forWritingTo: big)
        try handle.truncate(atOffset: UInt64(64 << 20) - 60)
        try handle.close()

        #expect(throws: ExtensionStoreError.tooLarge) { try store.copyPackage(from: source, id: other, version: "1.0") }
        #expect(names(in: packages.appending(path: other)).isEmpty)

        try FileManager.default.removeItem(at: source.appending(path: "content.js"))
        #expect(try store.copyPackage(from: source, id: other, version: "1.0").lastPathComponent == "1.0")
    }

    @Test("Catches: a manifest version that names a folder outside the packages, or one Chrome refuses", arguments: [
        "../../escape", "1.0-beta", "", "1.2.3.4.5", "1..2", "/tmp/x", "1.0/",
    ])
    func aVersionThatIsNotNumbersIsRefused(version: String) {
        #expect(throws: ExtensionStoreError.badVersion) { try store.copyPackage(from: source, id: other, version: version) }
        #expect(!FileManager.default.fileExists(atPath: packages.path))
    }

    @Test func onlyAFolderZIPOrCRXIsAPackage() throws {
        let text = source.deletingLastPathComponent().appending(path: "notes.txt")
        try Data("x".utf8).write(to: text)

        #expect(throws: ExtensionStoreError.notAPackage) { try store.copyPackage(from: text, id: other, version: "1.0") }
        #expect(throws: ExtensionStoreError.notAPackage) { try store.copyPackage(from: source.appending(path: "gone"), id: other, version: "1.0") }
        #expect(throws: ExtensionStoreError.badID) { try store.copyPackage(from: source, id: "../\(other)", version: "1.0") }
        #expect(!FileManager.default.fileExists(atPath: packages.path))
    }
}
