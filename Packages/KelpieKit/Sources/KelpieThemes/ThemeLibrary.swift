import Foundation
import KelpieCore
import Synchronization

/// The bundled VS Code themes of `scripts/editor-themes.sh`, each read once.
public final class ThemeLibrary: ThemeLoading {
    public static let bundled = ThemeLibrary(folder: Bundle.module.url(forResource: "themes", withExtension: nil))

    private struct Entry: Decodable {
        let id: String
        let uiTheme: String
    }

    let folder: URL?
    private let uiThemes: [String: String]
    private let cache = Mutex<[String: ThemeColours?]>([:])

    init(folder: URL?) {
        self.folder = folder
        uiThemes = Self.index(in: folder)
    }

    private static func index(in folder: URL?) -> [String: String] {
        guard let folder else {
            Log.editor.fault("Kelpie's theme folder is missing, so only the macOS themes apply")
            return [:]
        }
        do {
            let entries = try JSONDecoder().decode([Entry].self, from: Data(contentsOf: folder.appending(path: "index.json")))
            return Dictionary(entries.map { ($0.id, $0.uiTheme) }) { first, _ in first }
        } catch {
            Log.editor.fault("Kelpie's theme index is unreadable, so only the macOS themes apply: \(String(describing: error), privacy: .public)")
            return [:]
        }
    }

    public var ids: [String] {
        uiThemes.keys.sorted()
    }

    public func colours(of id: String) -> ThemeColours? {
        if let known = cache.withLock({ $0[id] }) { return known }
        guard let folder, let uiTheme = uiThemes[id] else { return nil }
        do {
            let colours = try VSCodeTheme.read("\(id).json", uiTheme: uiTheme) { try Data(contentsOf: folder.appending(path: $0)) }.colours
            cache.withLock { $0[id] = colours }
            return colours
        } catch {
            Log.editor.fault("Theme \(id, privacy: .public) is unreadable: \(error.description, privacy: .public)")
            cache.withLock { _ = $0.updateValue(nil, forKey: id) }
            return nil
        }
    }
}
