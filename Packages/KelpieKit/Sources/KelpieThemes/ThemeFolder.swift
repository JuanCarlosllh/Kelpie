import Foundation
import KelpieCore
import Synchronization

/// Imported VS Code extensions, one folder each with its `source.json`, read when the folder opens and kept current by each change.
public final class ThemeFolder: ThemeStoring {
    public static let environmentKey = "KELPIE_THEMES"
    static let sourceFile = "source.json"

    struct State {
        var extensions: [ImportedExtension] = []
        var colours: [String: ThemeColours] = [:]
    }

    public let root: URL
    private let bundled: any ThemeLoading
    let state: Mutex<State>

    public init(root: URL, bundled: any ThemeLoading = ThemeLibrary.bundled) {
        self.root = root
        self.bundled = bundled
        state = Mutex(Self.scan(root))
    }

    public static func resolve(environment: [String: String], home: String, variant: String) -> ThemeFolder {
        if let override = environment[environmentKey], !override.isEmpty {
            return ThemeFolder(root: URL(fileURLWithPath: override))
        }
        return ThemeFolder(root: URL(fileURLWithPath: "\(home)/Library/Application Support/Kelpie/themes-\(variant)"))
    }

    public func extensions() -> [ImportedExtension] {
        state.withLock { $0.extensions }
    }

    public func colours(of id: String) -> ThemeColours? {
        bundled.colours(of: id) ?? state.withLock { $0.colours[id] }
    }

    public func remove(extension id: String) throws(CommandError) {
        let imported = extensions().map(\.extensionID)
        guard Self.isExtensionID(id), imported.contains(id) else {
            throw .invalidArguments("no imported extension \(id); imported: \(imported.isEmpty ? "none" : imported.joined(separator: ", "))")
        }
        let folder = root.appending(path: id)
        if FileManager.default.fileExists(atPath: folder.path) {
            do {
                try FileManager.default.removeItem(at: folder)
            } catch {
                throw .invalidArguments("could not remove \(id): \(error.localizedDescription)")
            }
        }
        state.withLock { $0.drop(id) }
    }

    static func read(_ path: String, uiTheme: String?, in folder: URL) throws(ThemeFileError) -> VSCodeTheme {
        try VSCodeTheme.read(path, uiTheme: uiTheme) { try Data(contentsOf: folder.appending(path: $0)) }
    }

    /// Only ids the bundled editor rows offer, so a terminal-only theme such as Minimal Kiwi can take its VS Code colours.
    static func isBuiltIn(_ id: String) -> Bool {
        ThemeCatalog.bundled.contains(id, for: .editor)
    }

    /// The folder name of an extension, so it can never leave the root or hide as a dot folder.
    static func isExtensionID(_ id: String) -> Bool {
        !id.isEmpty && id.count <= 200 && !id.hasPrefix(".") && !id.contains("..")
            && id.unicodeScalars.allSatisfy { ("a" ... "z").contains($0) || ("0" ... "9").contains($0) || "._-".unicodeScalars.contains($0) }
    }

    private static func scan(_ root: URL) -> State {
        var state = State()
        guard FileManager.default.fileExists(atPath: root.path) else { return state }
        let folders: [URL]
        do {
            folders = try FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: nil)
        } catch {
            Log.themes.error("The themes folder is unreadable, so no imported theme loads: \(error.localizedDescription, privacy: .public)")
            return state
        }
        for folder in folders.sorted(by: { $0.lastPathComponent < $1.lastPathComponent }) where !folder.lastPathComponent.hasPrefix(".") {
            let source: ImportedExtension
            do {
                source = try JSONDecoder().decode(ImportedExtension.self, from: Data(contentsOf: folder.appending(path: sourceFile)))
            } catch {
                Log.themes.error("\(folder.lastPathComponent, privacy: .public) has no readable source.json: \(error.localizedDescription, privacy: .public)")
                continue
            }
            var themes: [ImportedExtension.Theme] = []
            for theme in source.themes where state.colours[theme.id] == nil && !isBuiltIn(theme.id) {
                do {
                    state.colours[theme.id] = try read(theme.path, uiTheme: theme.uiTheme, in: folder).colours
                    themes.append(theme)
                } catch {
                    Log.themes.error("Theme \(theme.id, privacy: .public) is unreadable and left out: \(error.description, privacy: .public)")
                }
            }
            guard !themes.isEmpty else { continue }
            state.extensions.append(ImportedExtension(
                extensionID: source.extensionID, title: source.title, url: source.url, origin: source.origin, themes: themes,
            ))
        }
        return state
    }
}

extension ThemeFolder.State {
    mutating func drop(_ extensionID: String) {
        for theme in extensions.first(where: { $0.extensionID == extensionID })?.themes ?? [] {
            colours[theme.id] = nil
        }
        extensions.removeAll { $0.extensionID == extensionID }
    }
}
