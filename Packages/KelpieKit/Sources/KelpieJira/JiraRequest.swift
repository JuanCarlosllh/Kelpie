import Foundation
import KelpieCore

public enum JiraRequest {
    public static let chunkSize = 100
    public static let timeout: TimeInterval = 15

    public static func chunks(_ keys: [JiraIssueKey]) -> [[JiraIssueKey]] {
        stride(from: 0, to: keys.count, by: chunkSize).map { Array(keys[$0 ..< min($0 + chunkSize, keys.count)]) }
    }

    public static func bulkFetch(_ keys: [JiraIssueKey], with credentials: JiraCredentials) throws(JiraError) -> URLRequest {
        guard isBareHost(credentials.site), let url = URL(string: "https://\(credentials.site)/rest/api/3/issue/bulkfetch") else {
            throw .invalidSite
        }
        var request = URLRequest(url: url, timeoutInterval: timeout)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue(authorization(credentials), forHTTPHeaderField: "Authorization")
        let body: [String: [String]] = ["issueIdsOrKeys": keys.map(\.rawValue), "fields": ["summary", "issuetype", "status"]]
        request.httpBody = try? JSONSerialization.data(withJSONObject: body, options: [.sortedKeys])
        return request
    }

    public static func icon(at url: URL, with credentials: JiraCredentials) throws(JiraError) -> URLRequest {
        guard url.scheme?.lowercased() == "https", url.port == nil, let host = url.host(percentEncoded: false),
              host.lowercased() == credentials.site.lowercased()
        else { throw .foreignHost }
        var request = URLRequest(url: url, timeoutInterval: timeout)
        request.setValue("image/*", forHTTPHeaderField: "Accept")
        request.setValue(authorization(credentials), forHTTPHeaderField: "Authorization")
        return request
    }

    static func isBareHost(_ site: String) -> Bool {
        site.wholeMatch(of: /[A-Za-z0-9]([A-Za-z0-9-]*[A-Za-z0-9])?(\.[A-Za-z0-9]([A-Za-z0-9-]*[A-Za-z0-9])?)*/) != nil
    }

    private static func authorization(_ credentials: JiraCredentials) -> String {
        "Basic " + Data("\(credentials.email):\(credentials.token)".utf8).base64EncodedString()
    }
}
