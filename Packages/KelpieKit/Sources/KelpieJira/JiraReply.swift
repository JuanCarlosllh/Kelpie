import Foundation
import KelpieCore

public enum JiraReply {
    public static let iconLimit = 256 * 1024

    public static func check(_ response: HTTPURLResponse) throws(JiraError) {
        switch response.statusCode {
        case 200 ..< 300: return
        case 401: throw .notAuthenticated
        case 403: throw .forbidden
        case 429:
            let seconds = response.value(forHTTPHeaderField: "Retry-After")
                .flatMap { Double($0.trimmingCharacters(in: .whitespaces)) }
                .flatMap { $0.isNaN ? nil : min(max($0, 1), 600) }
            throw .rateLimited(retryAfter: seconds.map { .seconds(Int($0)) })
        default: throw .failed(status: response.statusCode)
        }
    }

    public static func issues(from data: Data, asked: [JiraIssueKey]) throws(JiraError) -> [JiraIssueKey: JiraIssue] {
        let reply: Reply
        do {
            reply = try JSONDecoder().decode(Reply.self, from: data)
        } catch {
            Log.jira.error("Jira's reply could not be decoded: \(String(describing: error), privacy: .private)")
            throw .invalidReply
        }
        let wanted = Set(asked)
        var result: [JiraIssueKey: JiraIssue] = [:]
        for item in reply.issues where wanted.contains(item.key) {
            result[item.key] = JiraIssue(
                key: item.key,
                summary: item.fields.summary,
                typeName: item.fields.issuetype.name,
                typeIcon: item.fields.issuetype.iconUrl.flatMap { URL(string: $0) },
                status: item.fields.status.name,
                category: IssueStatusCategory(key: item.fields.status.statusCategory.key),
            )
        }
        return result
    }

    /// The picker answers in sections that may list one issue twice, and carries no status, so only the keys are kept.
    public static func pickedKeys(from data: Data) throws(JiraError) -> [JiraIssueKey] {
        let reply: PickerReply
        do {
            reply = try JSONDecoder().decode(PickerReply.self, from: data)
        } catch {
            Log.jira.error("Jira's picker reply could not be decoded: \(String(describing: error), privacy: .private)")
            throw .invalidReply
        }
        var seen: Set<JiraIssueKey> = []
        let keys = reply.sections.flatMap { $0.issues ?? [] }.compactMap { JiraIssueKey($0.key) }.filter { seen.insert($0).inserted }
        return Array(keys.prefix(JiraRequest.searchLimit))
    }

    public static func icon(from data: Data, response: HTTPURLResponse) throws(JiraError) -> Data {
        try check(response)
        guard response.mimeType?.lowercased().hasPrefix("image/") == true,
              data.count <= iconLimit, response.expectedContentLength <= Int64(iconLimit)
        else { throw .invalidReply }
        return data
    }

    private struct Reply: Decodable {
        let issues: [Item]
    }

    private struct PickerReply: Decodable {
        let sections: [PickerSection]
    }

    private struct PickerSection: Decodable {
        let issues: [PickerIssue]?
    }

    private struct PickerIssue: Decodable {
        let key: String
    }

    private struct Item: Decodable {
        let key: JiraIssueKey
        let fields: Fields
    }

    private struct Fields: Decodable {
        let summary: String
        let issuetype: IssueType
        let status: Status
    }

    private struct IssueType: Decodable {
        let name: String
        let iconUrl: String?
    }

    private struct Status: Decodable {
        let name: String
        let statusCategory: Category
    }

    private struct Category: Decodable {
        let key: String
    }
}
