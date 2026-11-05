public struct JiraAccount: Equatable, Sendable {
    public let site: String?
    public let email: String?

    public init(values: SettingValues) {
        site = values.effective(SettingDescriptor.jiraSite.key)?.text
        email = values.effective(SettingDescriptor.jiraEmail.key)?.text
    }

    /// The Keychain account of the token, so another site or email never reads it.
    public var keychainAccount: String? {
        guard let site, let email else { return nil }
        return "\(email.lowercased())@\(site)"
    }
}

/// Receives the Jira account on every settings change and after the token is saved or removed.
@MainActor
public protocol JiraConfiguring: AnyObject {
    func apply(_ account: JiraAccount)
    func tokenChanged()
}
