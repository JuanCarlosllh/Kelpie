public enum UsageTab: String, CaseIterable, Codable, Sendable {
    case now, history, activity

    public var title: String {
        switch self {
        case .now: "Now"
        case .history: "History"
        case .activity: "Activity"
        }
    }

    public static func target(in arguments: [String: String]) throws(CommandError) -> UsageTab? {
        try arguments.rejectUnknown(allowing: "tab")
        guard let value = arguments["tab"] else { return nil }
        guard let tab = UsageTab(rawValue: value) else {
            throw .invalidArguments("tab must be one of \(allCases.map(\.rawValue).joined(separator: ", "))")
        }
        return tab
    }
}
