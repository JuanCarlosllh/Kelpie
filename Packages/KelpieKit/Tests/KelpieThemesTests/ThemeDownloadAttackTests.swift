import Foundation
import KelpieCore
@testable import KelpieThemes
import Synchronization
import Testing

private func atkRoot() -> URL {
    FileManager.default.temporaryDirectory.appending(path: "kelpie-atk-\(UUID().uuidString)")
}

private func atkTheme(_ background: String = "#101010", terminal: Bool = false, include: String? = nil) -> Data {
    var colors: [String: String] = ["editor.background": background]
    if terminal { for key in VSCodeTheme.ansi { colors[key] = "#aa5500" } }
    var object: [String: Any] = ["type": "dark", "colors": colors, "tokenColors": []]
    if let include { object["include"] = include }
    return (try? JSONSerialization.data(withJSONObject: object)) ?? Data()
}

private final class AtkSpy: ThemeFetching, Sendable {
    let requested = Mutex<[URL]>([])
    private let reply: @Sendable (URL) -> Data?

    init(_ reply: @escaping @Sendable (URL) -> Data?) {
        self.reply = reply
    }

    func fetch(_ url: URL) async throws(CommandError) -> Data? {
        requested.withLock { $0.append(url) }
        return reply(url)
    }

    var urls: [URL] {
        requested.withLock { $0 }
    }
}

private func atkManifest(publisher: String = "pub", name: String = "ext", _ themes: [(String, String)]) -> Data {
    let list = themes.map { ["label": $0.0, "path": $0.1, "uiTheme": "vs-dark"] }
    let object: [String: Any] = ["publisher": publisher, "name": name, "contributes": ["themes": list]]
    return (try? JSONSerialization.data(withJSONObject: object)) ?? Data()
}

private func atkDownloadMessage(_ downloads: ThemeDownloads, _ url: String) async -> String? {
    do {
        _ = try await downloads.download(url)
        return nil
    } catch {
        if case let .invalidArguments(text) = error { return text }
        return "\(error)"
    }
}

private func atkIsRaw(_ url: URL, _ name: String) -> Bool {
    url.host() == "raw.githubusercontent.com" && url.lastPathComponent == name
}

@Suite("Attacks on theme downloads") struct ThemeDownloadAttackTests {
    @Test("Catches: a manifest path with percent-encoded dots climbs out of the extension folder on the server")
    func encodedTraversalStaysInsideTheFolder() async {
        let spy = AtkSpy { url in
            atkIsRaw(url, "package.json") ? atkManifest([("T", "themes/%2e%2e/%2e%2e/%2E%2E/torvalds/linux/master/README.json")]) : nil
        }
        _ = await atkDownloadMessage(ThemeDownloads(transport: spy), "https://github.com/o/r")
        for url in spy.urls {
            let text = url.absoluteString.lowercased()
            #expect(!text.contains("%2e") && !text.contains("%2f") && !text.contains("%5c"), "asked \(url)")
        }
    }

    @Test("Catches: a query or fragment in a manifest path changes which file is asked for")
    func questionMarkInAPathIsPartOfTheName() async {
        let spy = AtkSpy { url in atkIsRaw(url, "package.json") ? atkManifest([("T", "themes/a?x=1#frag.json")]) : nil }
        _ = await atkDownloadMessage(ThemeDownloads(transport: spy), "https://github.com/o/r")
        for url in spy.urls where url.host() == "raw.githubusercontent.com" && url.lastPathComponent != "package.json" {
            #expect(url.query() == nil && url.fragment() == nil && url.host() == "raw.githubusercontent.com", "asked \(url)")
        }
    }

    @Test("Catches: a publisher or name from the manifest rewrites the Open VSX route")
    func openVSXRouteHasTwoSegments() async {
        for (publisher, name) in [("x/../../y", "n"), ("..", "..%2fadmin"), ("p", "n/versions/1.0.0/file"), ("p?q=1", "n#f")] {
            let spy = AtkSpy { url in atkIsRaw(url, "package.json") ? atkManifest(publisher: publisher, name: name, [("T", "t.json")]) : nil }
            _ = await atkDownloadMessage(ThemeDownloads(transport: spy), "https://github.com/o/r")
            let api = spy.urls.filter { $0.host() == "open-vsx.org" }
            for url in api {
                let parts = url.pathComponents
                #expect(parts.count == 5 && !parts.contains("..") && url.query() == nil && url.fragment() == nil, "\(publisher) \(name) asked \(url)")
            }
        }
    }

    @Test("Catches: a theme file that is present but is not a theme is treated as missing and sent to Open VSX")
    func brokenThemeIsNotAMissingFile() async throws {
        let spy = AtkSpy { url in
            switch url.lastPathComponent {
            case "package.json" where url.host() == "raw.githubusercontent.com": atkManifest([("A", "a.json"), ("B", "b.json")])
            case "a.json": atkTheme()
            case "b.json": Data("not json".utf8)
            default: nil
            }
        }
        let download = try await ThemeDownloads(transport: spy).download("https://github.com/o/r")
        #expect(download.origin == "repository")
        #expect(!spy.urls.contains { $0.host() == "open-vsx.org" })
        let root = atkRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let imported = try ThemeFolder(root: root).save(download)
        #expect(imported.added == ["a"])
        #expect(imported.skipped["B"] != nil)
    }

    @Test("Catches: a reply of exactly the cap is refused, or one byte over it is accepted")
    func capBoundaries() async {
        let manifest = atkManifest([("A", "a.json")])
        let exact = manifest + Data(repeating: 0x20, count: ThemeDownloads.manifestCap - manifest.count)
        let over = exact + Data([0x20])
        let theme = atkTheme()
        let exactTheme = theme + Data(repeating: 0x20, count: ThemeDownloads.themeCap - theme.count)
        for (reply, themeReply, expectsLarger) in [(exact, exactTheme, false), (over, exactTheme, true), (exact, exactTheme + Data([0x20]), true)] {
            let spy = AtkSpy { url in
                switch url.lastPathComponent {
                case "package.json" where url.host() == "raw.githubusercontent.com": reply
                case "a.json": themeReply
                default: nil
                }
            }
            let message = await atkDownloadMessage(ThemeDownloads(transport: spy), "https://github.com/o/r")
            #expect((message?.contains("larger than") == true) == expectsLarger, "\(message ?? "ok")")
            if expectsLarger { #expect(!spy.urls.contains { $0.host() == "open-vsx.org" }) }
        }
    }
}

private func atkPeakResident() -> UInt64 {
    var info = mach_task_basic_info()
    var count = mach_msg_type_number_t(MemoryLayout<mach_task_basic_info>.size / MemoryLayout<natural_t>.size)
    let status = withUnsafeMutablePointer(to: &info) { pointer in
        pointer.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
            task_info(mach_task_self_, task_flavor_t(MACH_TASK_BASIC_INFO), $0, &count)
        }
    }
    return status == KERN_SUCCESS ? info.resident_size_max : 0
}

private func atkRun(_ tool: String, _ arguments: [String], in directory: URL) throws {
    let process = Process()
    process.executableURL = URL(fileURLWithPath: tool)
    process.arguments = arguments
    process.currentDirectoryURL = directory
    process.standardOutput = FileHandle.nullDevice
    process.standardError = FileHandle.nullDevice
    try process.run()
    process.waitUntilExit()
    #expect(process.terminationStatus == 0, "\(tool) failed")
}

private func atkVSIX(in work: URL, entries: [String: Data]) throws -> Data {
    for (name, data) in entries {
        let url = work.appending(path: name)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: url)
    }
    try atkRun("/usr/bin/zip", ["-q", "-r", "package.vsix", "extension"], in: work)
    return try Data(contentsOf: work.appending(path: "package.vsix"))
}

@Suite("Attacks on Open VSX packages") struct PackageAttackTests {
    @Test("Catches: unzip patterns in a theme path select other entries of the archive")
    func patternCharactersMatchNothing() throws {
        let work = atkRoot()
        try FileManager.default.createDirectory(at: work, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: work) }
        let vsix = try atkVSIX(in: work, entries: [
            "extension/package.json": Data("{}".utf8), "extension/themes/a1.json": Data("one".utf8), "extension/themes/a2.json": Data("two".utf8),
            "extension/themes/b.json": Data("bee".utf8),
        ])
        let entries = try PackageEntries(vsix)
        #expect(try entries.data("package.json", cap: ThemeDownloads.themeCap) == Data("{}".utf8))
        #expect(try entries.data("themes/a1.json", cap: ThemeDownloads.themeCap) == Data("one".utf8))
        for pattern in [
            "themes/*",
            "themes/a?.json",
            "themes/a[12].json",
            "themes/*.json",
            "*",
            "themes/a1.jso[n]",
            "themes/\\a1.json",
            "../extension/package.json",
        ] {
            #expect(try entries.data(pattern, cap: ThemeDownloads.themeCap) == nil, "\(pattern) matched")
        }
        #expect(try entries.data("themes", cap: ThemeDownloads.themeCap) == nil)
        #expect(try entries.data("themes/a1.json/", cap: ThemeDownloads.themeCap) == nil)
    }

    @Test("Catches: a package whose entry inflates far past the cap is read whole into memory before the cap is checked")
    func zipBombIsStoppedAtTheCap() async throws {
        let work = atkRoot()
        try FileManager.default.createDirectory(at: work, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: work) }
        try FileManager.default.createDirectory(at: work.appending(path: "extension"), withIntermediateDirectories: true)
        try atkRun("/usr/sbin/mkfile", ["-n", "256m", "package.json"], in: work.appending(path: "extension"))
        try atkRun("/usr/bin/zip", ["-q", "-r", "package.vsix", "extension"], in: work)
        let vsix = try Data(contentsOf: work.appending(path: "package.vsix"))
        #expect(vsix.count < 2 << 20)
        let spy = AtkSpy { url in
            switch url.host() {
            case "raw.githubusercontent.com": url.lastPathComponent == "package.json" ? atkManifest([("T", "t.json")]) : nil
            case "open-vsx.org" where url.lastPathComponent == "latest":
                Data(#"{"version": "1.0.0", "files": {"download": "https://open-vsx.org/files/p.vsix"}}"#.utf8)
            case "open-vsx.org": vsix
            default: nil
            }
        }
        let before = atkPeakResident()
        let message = await atkDownloadMessage(ThemeDownloads(transport: spy), "https://github.com/o/r")
        let growth = atkPeakResident() &- before
        #expect(message?.contains("larger than") == true, "\(message ?? "ok")")
        #expect(growth < 64 << 20, "peak memory grew by \(growth >> 20) MiB for a 1 MiB manifest cap")
    }
}
