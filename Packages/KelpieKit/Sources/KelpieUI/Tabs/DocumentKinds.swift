import Foundation
import KelpieCore
import WebKit

@MainActor
public enum DocumentKinds {
    public static func all(changes: any ChangeReading, watcher: any FolderWatching, widths: MarkdownWidths, browserStore: UUID) -> [any DocumentKind] {
        [
            FileKind(changes: changes), DiffKind(changes: changes), MarkdownKind(watcher: watcher, widths: widths),
            BrowserKind(store: WKWebsiteDataStore(forIdentifier: browserStore)),
        ]
    }
}
