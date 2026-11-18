public extension SettingDescriptor {
    static let jiraSite = SettingDescriptor(
        key: "jira.site", title: "Site", keywords: ["atlassian", "url"], section: .jira, group: "Account", kind: .host,
        note: "Your Jira Cloud site, such as acme.atlassian.net.", defaultTitle: "acme.atlassian.net",
    )
    static let jiraEmail = SettingDescriptor(
        key: "jira.email", title: "Email", section: .jira, group: "Account", kind: .text, defaultTitle: "you@example.com",
    )
    static let jiraToken = SettingDescriptor(
        key: "jira.token", title: "API token", keywords: ["password", "api key"], section: .jira, group: "Account", kind: .secret,
        note: "Kept in the login Keychain, never in the settings file.",
    )
}
