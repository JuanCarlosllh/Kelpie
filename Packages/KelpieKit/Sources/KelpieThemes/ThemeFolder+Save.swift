import Foundation
import KelpieCore

extension ThemeFolder {
    static let maxThemes = 50

    /// Writes the extension beside the others, then swaps it in whole, so a failed import leaves the earlier one as it was.
    public func save(_ download: ThemeDownload) throws(CommandError) -> ThemeImport {
        guard Self.isExtensionID(download.extensionID) else { throw .invalidArguments("\(download.extensionID) is no extension id") }
        let owners = Dictionary(
            extensions().filter { $0.extensionID != download.extensionID }.flatMap { owner in owner.themes.map { ($0.id, owner.title) } },
        ) { first, _ in first }
        var added: [ImportedExtension.Theme] = []
        var colours: [String: ThemeColours] = [:]
        var skipped: [String: String] = [:]
        for (index, theme) in download.themes.enumerated() {
            guard index < Self.maxThemes else {
                skipped[theme.label] = "only the first \(Self.maxThemes) themes of an extension are imported"
                continue
            }
            let folded = Self.id(for: theme.label)
            let id = folded.isEmpty ? Self.id(for: "\(download.extensionID) \(index + 1)") : folded
            if Self.isBuiltIn(id) {
                skipped[theme.label] = "\(id) is built into Kelpie"
            } else if let owner = owners[id] {
                skipped[theme.label] = "\(id) belongs to \(owner)"
            } else if colours[id] != nil {
                skipped[theme.label] = "\(id) is listed twice"
            } else {
                do {
                    let path = try ExtensionPath.resolve(theme.path, from: "")
                    let read = try VSCodeTheme.read(path, uiTheme: theme.uiTheme) { file in
                        guard let data = download.files[file] else { throw CocoaError(.fileNoSuchFile) }
                        return data
                    }
                    colours[id] = read.colours
                    added.append(ImportedExtension.Theme(
                        id: id, title: theme.label, uiTheme: theme.uiTheme, path: path, isDark: read.isDark, hasTerminal: read.colours.terminal != nil,
                    ))
                } catch {
                    skipped[theme.label] = error.description
                }
            }
        }
        guard !added.isEmpty else {
            let reasons = skipped.sorted { $0.key < $1.key }.map { "\($0.key): \($0.value)" }
            throw .invalidArguments("no theme of \(download.title) could be added" + (reasons.isEmpty ? "" : "; " + reasons.joined(separator: "; ")))
        }
        let source = ImportedExtension(
            extensionID: download.extensionID, title: download.title, url: download.url, origin: download.origin, themes: added,
        )
        try write(source, files: download.files)
        state.withLock { state in
            state.drop(download.extensionID)
            state.extensions.append(source)
            state.colours.merge(colours) { $1 }
        }
        return ThemeImport(extensionID: download.extensionID, added: added.map(\.id), skipped: skipped)
    }

    /// The label in lowercase ASCII, with each run of other characters as one dash.
    static func id(for label: String) -> String {
        let folded = label.folding(options: [.diacriticInsensitive, .caseInsensitive, .widthInsensitive], locale: Locale(identifier: "en_US_POSIX"))
        var id = ""
        var gap = false
        for scalar in folded.unicodeScalars {
            guard ("a" ... "z").contains(scalar) || ("0" ... "9").contains(scalar) else {
                gap = true
                continue
            }
            if gap, !id.isEmpty { id.append("-") }
            id.unicodeScalars.append(scalar)
            gap = false
        }
        return String(id.prefix(100))
    }

    private func write(_ source: ImportedExtension, files: [String: Data]) throws(CommandError) {
        let manager = FileManager.default
        let incoming = root.appending(path: ".incoming-\(UUID().uuidString)")
        let previous = root.appending(path: ".previous-\(UUID().uuidString)")
        let target = root.appending(path: source.extensionID)
        do {
            try manager.createDirectory(at: incoming, withIntermediateDirectories: true)
            for (path, data) in files {
                guard (try? ExtensionPath.resolve(path, from: "")) == path else { throw ThemeFileError.outsideExtension(path) }
                let url = incoming.appending(path: path)
                try manager.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
                try data.write(to: url)
            }
            try JSONEncoder().encode(source).write(to: incoming.appending(path: Self.sourceFile))
            if manager.fileExists(atPath: target.path) { try manager.moveItem(at: target, to: previous) }
            try manager.moveItem(at: incoming, to: target)
        } catch {
            Self.discard(incoming)
            if manager.fileExists(atPath: previous.path), !manager.fileExists(atPath: target.path) {
                do {
                    try manager.moveItem(at: previous, to: target)
                } catch {
                    let reason = error.localizedDescription
                    Log.themes.fault("The earlier import of \(source.extensionID, privacy: .public) was lost: \(reason, privacy: .public)")
                }
            }
            throw .invalidArguments("could not write \(source.title) to the themes folder: \(error.localizedDescription)")
        }
        Self.discard(previous)
    }

    private static func discard(_ folder: URL) {
        guard FileManager.default.fileExists(atPath: folder.path) else { return }
        do {
            try FileManager.default.removeItem(at: folder)
        } catch {
            Log.themes.error("Could not remove \(folder.lastPathComponent, privacy: .public): \(error.localizedDescription, privacy: .public)")
        }
    }
}
