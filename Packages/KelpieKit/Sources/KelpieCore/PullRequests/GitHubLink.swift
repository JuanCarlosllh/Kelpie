import Foundation

public enum GitHubLink {
    /// A URL from the network reaches the browser only as a GitHub page.
    public static func page(_ url: URL?) -> URL? {
        guard let url, url.scheme == "https", url.host() == "github.com" else { return nil }
        return url
    }
}
