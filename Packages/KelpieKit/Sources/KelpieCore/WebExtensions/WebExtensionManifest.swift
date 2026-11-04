/// WebKit drops the permissions it does not know without a word, so the install sheet compares the manifest with what it kept.
public enum WebExtensionManifest {
    static let keysWithoutUI = ["chrome_url_overrides", "devtools_page", "omnibox", "side_panel"]
    static let refused: Set = ["nativeMessaging"]

    public static func unsupported(manifest: [String: Any], recognized: Set<String>) -> [String] {
        let asked = ["permissions", "optional_permissions"]
            .flatMap { manifest[$0] as? [Any] ?? [] }
            .compactMap { $0 as? String }
            .filter { $0 != "<all_urls>" && !$0.contains("://") }
        let permissions = asked.filter { !recognized.contains($0) || refused.contains($0) }
        return Set(permissions + keysWithoutUI.filter { manifest[$0] != nil }).sorted()
    }
}
