import Foundation

/// An extension's own pages load from `webkit-extension://<id>/`, where the id is the Kelpie id the host gave its context.
public enum ExtensionPage {
    public static let scheme = "webkit-extension"

    public static func id(of url: URL) -> String? {
        guard url.scheme?.lowercased() == scheme, let host = url.host(), ExtensionID.isValid(host) else { return nil }
        return host
    }
}
