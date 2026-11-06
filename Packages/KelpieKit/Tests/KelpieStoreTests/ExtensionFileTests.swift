import Foundation
import KelpieCore
import KelpieStore
import Testing

@MainActor
struct ExtensionFileTests {
    private let folder: URL
    private let store: ExtensionFile
    private let source: URL
    private let ublock = "ddkjiahejlhfcafbddmgiahcphecmpfh"
    private let other = "ikmkpigpnfjpljibigojomcfepbnhjbl"

    init() throws {
        let temporary = try FileManager.default.url(
            for: .itemReplacementDirectory, in: .userDomainMask, appropriateFor: URL(fileURLWithPath: NSTemporaryDirectory()), create: true,
        )
        folder = temporary.appending(path: "Kelpie/extensions")
        store = ExtensionFile(folder: folder)
        source = temporary.appending(path: "my-extension")
        try write("manifest.json", #"{"manifest_version":3,"name":"Probe","version":"1.0"}"#)
        try write("content.js", "document.title = 'probe'")
    }

    private func write(_ name: String, _ text: String, in root: URL? = nil) throws {
        let file = (root ?? source).appending(path: name)
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(text.utf8).write(to: file)
    }

    private func names(in url: URL) -> Set<String> {
        Set((try? FileManager.default.contentsOfDirectory(atPath: url.path)) ?? [])
    }

    private var packages: URL {
        folder.appending(path: "packages")
    }

    enum Kind: String, CaseIterable {
        case folder, zip, crx
    }

    private func sample(_ kind: Kind, text: String) throws -> URL {
        let parent = source.deletingLastPathComponent()
        switch kind {
        case .folder:
            let directory = parent.appending(path: "folder-\(text)", directoryHint: .isDirectory)
            try write("manifest.json", text, in: directory)
            return directory
        case .zip, .crx:
            let archive = parent.appending(path: "archive-\(text).\(kind.rawValue)")
            try Data(text.utf8).write(to: archive)
            return archive
        }
    }

    @Test("Catches: a pending update or a grant lost at relaunch, so an extension runs without the approval it waits for")
    func theListSurvivesARelaunch() throws {
        let saved = InstalledExtensions(
            extensions: [
                InstalledExtension(
                    id: other, name: "Probe", version: "1.0", source: .file(path: source.path), enabled: false,
                    permissions: ["storage", "tabs"], sites: ["<all_urls>"], pendingUpdate: .init(version: "1.1", added: ["cookies"]),
                ),
                InstalledExtension(id: ublock, name: "uBlock Origin Lite", version: "2025.1.1", source: .store, permissions: ["declarativeNetRequest"]),
            ],
            lastChecked: Date(timeIntervalSinceReferenceDate: 800_000_000.25),
        )

        try store.save(saved)

        #expect(ExtensionFile(folder: folder).load() == saved)
    }

    @Test("Catches: a corrupt list read as empty, now or at the next launch, deletes every package, so the list moved aside is useless")
    func aCorruptListIsKeptAsideWithItsPackages() throws {
        let package = try store.copyPackage(from: source, id: other, version: "1.0")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try Data("not json".utf8).write(to: store.url)

        #expect(store.reconcile() == InstalledExtensions())
        #expect(ExtensionFile(folder: folder).reconcile() == InstalledExtensions())

        let aside = try #require(names(in: folder).first { $0.hasPrefix("extensions.json.corrupt-") })
        #expect(try String(contentsOf: folder.appending(path: aside), encoding: .utf8) == "not json")
        #expect(FileManager.default.fileExists(atPath: package.appending(path: "manifest.json").path))
    }

    @Test func aCorruptListThatCannotBeMovedIsNeverOverwritten() throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try Data("not json".utf8).write(to: store.url)
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: folder.path)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: folder.path) }

        #expect(store.load() == InstalledExtensions())
        #expect(throws: ExtensionStoreError.readOnly) { try store.save(InstalledExtensions()) }
        #expect(try Data(contentsOf: store.url) == Data("not json".utf8))
    }

    @Test("Catches: a file deleted from the folder stays in the package after a reinstall, so WebKit still loads it")
    func aFolderReinstallReplacesItsPackage() throws {
        try write("old.js", "stale")
        _ = try store.copyPackage(from: source, id: other, version: "1.0")
        try FileManager.default.removeItem(at: source.appending(path: "old.js"))
        try write("content.js", "document.title = 'second'")

        let package = try store.copyPackage(from: source, id: other, version: "1.0")

        #expect(store.package(id: other, version: "1.0") == package)
        #expect(names(in: package) == ["manifest.json", "content.js"])
        #expect(try String(contentsOf: package.appending(path: "content.js"), encoding: .utf8) == "document.title = 'second'")
        #expect(names(in: packages.appending(path: other)) == ["1.0"])
    }

    @Test("Catches: an archive copied without its kind, so the package of its version is never found", arguments: [
        ("probe.CRX", "1.0.crx"), ("probe.zip", "1.0.zip"),
    ])
    func anArchiveKeepsItsKind(name: String, package: String) throws {
        let archive = source.deletingLastPathComponent().appending(path: name)
        try Data("PK\u{3}\u{4}".utf8).write(to: archive)

        let copied = try store.copyPackage(from: archive, id: other, version: "1.0")

        #expect(copied.lastPathComponent == package)
        #expect(store.package(id: other, version: "1.0") == copied)
        #expect(try Data(contentsOf: copied) == Data("PK\u{3}\u{4}".utf8))
    }

    @Test("Catches: a link to a private file copied into the package, where the extension can read it")
    func aFolderWithALinkIsRefused() throws {
        try FileManager.default.createSymbolicLink(at: source.appending(path: "keys"), withDestinationURL: URL(fileURLWithPath: "/etc/hosts"))

        #expect(throws: ExtensionStoreError.holdsLink) { try store.copyPackage(from: source, id: other, version: "1.0") }
        #expect(names(in: packages.appending(path: other)).isEmpty)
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

    @Test func removingAnExtensionDeletesOnlyItsPackages() throws {
        _ = try store.copyPackage(from: source, id: other, version: "1.0")
        _ = try store.copyPackage(from: source, id: other, version: "1.1")
        let kept = try store.copyPackage(from: source, id: ublock, version: "1.0")

        store.removePackages(of: other)

        #expect(names(in: packages) == [ublock])
        #expect(store.package(id: ublock, version: "1.0") == kept)
    }

    @Test("Catches: a launch that keeps orphan packages forever, deletes an approved update's package, or loads an entry with no package")
    func launchReconcilesPackagesAndEntries() throws {
        let missing = "aaaabbbbccccddddeeeeffffgggghhhh"
        let waiting = "ppppoooonnnnmmmmllllkkkkjjjjiiii"
        let orphan = "abcdefghijklmnopabcdefghijklmnop"
        _ = try store.copyPackage(from: source, id: other, version: "0.9")
        _ = try store.copyPackage(from: source, id: other, version: "1.0")
        _ = try store.copyPackage(from: source, id: other, version: "2.0")
        try write(".incoming-left", "x", in: packages.appending(path: other))
        _ = try store.copyPackage(from: source, id: orphan, version: "1.0")
        _ = try store.copyPackage(from: source, id: waiting, version: "1.0")
        let kept = InstalledExtension(id: other, name: "Probe", version: "1.0", source: .store, pendingUpdate: .init(version: "2.0", added: ["tabs"]))
        let stale = InstalledExtension(id: waiting, name: "Waiting", version: "1.0", source: .store, pendingUpdate: .init(version: "3.0", added: []))
        try store.save(InstalledExtensions(extensions: [
            kept, InstalledExtension(id: missing, name: "Missing", version: "1.0", source: .store), stale,
        ]))
        var cleared = stale
        cleared.pendingUpdate = nil
        let expected = InstalledExtensions(extensions: [kept, cleared])

        #expect(store.reconcile() == expected)

        #expect(ExtensionFile(folder: folder).load() == expected)
        #expect(names(in: packages) == [other, waiting])
        #expect(names(in: packages.appending(path: other)) == ["1.0", "2.0"])
    }

    @Test("Catches: a launch that deletes every package when the list file is missing, so a list the user moved aside loses its extensions")
    func aMissingListKeepsEveryPackage() throws {
        _ = try store.copyPackage(from: source, id: other, version: "1.0")
        try store.save(InstalledExtensions(extensions: [InstalledExtension(id: other, name: "Probe", version: "1.0", source: .store)]))
        try FileManager.default.moveItem(at: store.url, to: folder.appending(path: "put-back-later.json"))

        #expect(ExtensionFile(folder: folder).reconcile() == InstalledExtensions())

        #expect(names(in: packages.appending(path: other)) == ["1.0"])
    }

    @Test("Catches: a launch that deletes packages when the unreadable list cannot be moved aside and saving is off")
    func anUnmovableCorruptListKeepsEveryPackage() throws {
        _ = try store.copyPackage(from: source, id: other, version: "1.0")
        try Data("not json".utf8).write(to: store.url)
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: folder.path)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: folder.path) }

        #expect(ExtensionFile(folder: folder).reconcile() == InstalledExtensions())

        #expect(names(in: packages.appending(path: other)) == ["1.0"])
        #expect(try Data(contentsOf: store.url) == Data("not json".utf8))
    }

    @Test("Catches: a guard that switches reconcile off for a readable empty list, so orphans pile up for ever")
    func aReadableEmptyListStillDeletesOrphans() throws {
        _ = try store.copyPackage(from: sample(.zip, text: "x"), id: other, version: "1.0")
        try store.save(InstalledExtensions())

        _ = ExtensionFile(folder: folder).reconcile()

        #expect(names(in: packages).isEmpty)
    }

    @Test("Catches: a reinstall as another kind leaves the old copy, which wins at the next lookup", arguments: Kind.allCases, Kind.allCases)
    func aReinstallLeavesOneCopyOfTheNewKind(first: Kind, second: Kind) throws {
        _ = try store.copyPackage(from: sample(first, text: "old"), id: other, version: "2.1")

        let placed = try store.copyPackage(from: sample(second, text: "new"), id: other, version: "2.1")

        #expect(names(in: packages.appending(path: other)) == [placed.lastPathComponent])
        #expect(store.package(id: other, version: "2.1") == placed)
        try store.save(InstalledExtensions(extensions: [InstalledExtension(id: other, name: "Probe", version: "2.1", source: .store)]))
        _ = ExtensionFile(folder: folder).reconcile()
        #expect(names(in: packages.appending(path: other)) == [placed.lastPathComponent])
    }

    @Test("Catches: a refused reinstall that removes the copy that works")
    func aRefusedReinstallKeepsTheOldCopy() throws {
        _ = try store.copyPackage(from: source, id: other, version: "1.0")
        let huge = source.deletingLastPathComponent().appending(path: "huge.zip")
        #expect(FileManager.default.createFile(atPath: huge.path, contents: nil))
        let handle = try FileHandle(forWritingTo: huge)
        try handle.truncate(atOffset: UInt64(64 << 20) + 1)
        try handle.close()

        #expect(throws: ExtensionStoreError.tooLarge) { try store.copyPackage(from: huge, id: other, version: "1.0") }
        let missing = source.deletingLastPathComponent().appending(path: "missing.crx")
        #expect(throws: ExtensionStoreError.notAPackage) { try store.copyPackage(from: missing, id: other, version: "1.0") }

        #expect(names(in: packages.appending(path: other)) == ["1.0"])
    }

    @Test("Catches: a reinstall that removes another version or another extension whose package name shares a prefix")
    func aReinstallTouchesOnlyItsOwnVersion() throws {
        _ = try store.copyPackage(from: sample(.zip, text: "a"), id: other, version: "1.0")
        _ = try store.copyPackage(from: sample(.zip, text: "b"), id: other, version: "1.0.1")
        _ = try store.copyPackage(from: sample(.crx, text: "c"), id: other, version: "1")
        _ = try store.copyPackage(from: sample(.folder, text: "d"), id: other, version: "10.0")
        _ = try store.copyPackage(from: sample(.zip, text: "e"), id: ublock, version: "1.0")

        _ = try store.copyPackage(from: sample(.crx, text: "f"), id: other, version: "1.0")

        #expect(names(in: packages.appending(path: other)) == ["1.crx", "1.0.1.zip", "1.0.crx", "10.0"])
        #expect(names(in: packages.appending(path: ublock)) == ["1.0.zip"])
    }

    @Test func eachCheckoutAndVariantGetsItsOwnFolder() {
        let home = "/Users/me"

        #expect(ExtensionFile.resolve(environment: ["KELPIE_EXTENSIONS": "/tmp/e"], home: home, variant: "debug").url.path == "/tmp/e/extensions.json")
        #expect(
            ExtensionFile.resolve(environment: ["KELPIE_EXTENSIONS": ""], home: home, variant: "debug").url.path
                == "/Users/me/Library/Application Support/Kelpie/extensions-debug/extensions.json",
        )
    }
}
