import Foundation
import KelpieCore

public enum JiraRequest {
    public static let chunkSize = 100
    public static let timeout: TimeInterval = 15

    public static func chunks(_ keys: [JiraIssueKey]) -> [[JiraIssueKey]] {
        stride(from: 0, to: keys.count, by: chunkSize).map { Array(keys[$0 ..< min($0 + chunkSize, keys.count)]) }
    }

    public static func bulkFetch(_ keys: [JiraIssueKey], with credentials: JiraCredentials) throws(JiraError) -> URLRequest {
        guard JiraSite.isBareHost(credentials.site), let url = URL(string: "https://\(credentials.site)/rest/api/3/issue/bulkfetch") else {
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

    public static let detailFields = [
        "summary", "description", "status", "issuetype", "priority", "assignee", "reporter", "parent", "subtasks",
        "issuelinks", "labels", "components", "fixVersions", "duedate", "created", "updated", "resolution",
    ]
    public static let commentLimit = 50

    public static func fieldCatalog(with credentials: JiraCredentials) throws(JiraError) -> URLRequest {
        try get("field", query: [], with: credentials)
    }

    public static func issue(_ key: JiraIssueKey, fields: JiraFieldIDs, with credentials: JiraCredentials) throws(JiraError) -> URLRequest {
        let names = detailFields + [fields.team, fields.sprint].compactMap(\.self)
        return try get("issue/\(key.rawValue)", query: [URLQueryItem(name: "fields", value: names.joined(separator: ","))], with: credentials)
    }

    public static func comments(of key: JiraIssueKey, with credentials: JiraCredentials) throws(JiraError) -> URLRequest {
        try get(
            "issue/\(key.rawValue)/comment",
            query: [URLQueryItem(name: "orderBy", value: "-created"), URLQueryItem(name: "maxResults", value: String(commentLimit))],
            with: credentials,
        )
    }

    public static let searchLimit = 20

    /// Jira's picker matches keys and summary words, and ranks the issues the user viewed first.
    public static func picker(_ text: String, with credentials: JiraCredentials) throws(JiraError) -> URLRequest {
        let query = [("query", text), ("showSubTasks", "true"), ("showSubTaskParent", "true")]
        return try get("issue/picker", query: query.map { URLQueryItem(name: $0.0, value: $0.1) }, with: credentials)
    }

    private static let unreserved = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-._~")

    private static func get(_ path: String, query: [URLQueryItem], with credentials: JiraCredentials) throws(JiraError) -> URLRequest {
        var components = URLComponents()
        components.scheme = "https"
        components.host = credentials.site
        components.path = "/rest/api/3/\(path)"
        components.percentEncodedQueryItems = query.isEmpty ? nil : query.map {
            URLQueryItem(name: $0.name, value: $0.value?.addingPercentEncoding(withAllowedCharacters: unreserved))
        }
        guard JiraSite.isBareHost(credentials.site), let url = components.url else { throw .invalidSite }
        var request = URLRequest(url: url, timeoutInterval: timeout)
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue(authorization(credentials), forHTTPHeaderField: "Authorization")
        return request
    }

    private static func authorization(_ credentials: JiraCredentials) -> String {
        "Basic " + Data("\(credentials.email):\(credentials.token)".utf8).base64EncodedString()
    }
}
