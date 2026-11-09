import Foundation
import KelpieCore
import Testing

struct ClaudeActivityTests {
    /// Monday 9 November 2026, 13:00 UTC.
    private let monday = Date(timeIntervalSince1970: 1_794_229_200)

    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .gmt
        calendar.firstWeekday = 2
        return calendar
    }

    private func use(_ folder: String, _ tokens: Int, model: String = "claude-opus-5-5", hoursAgo: Double = 0) -> TokenUse {
        TokenUse(hour: monday.addingTimeInterval(-hoursAgo * 3600), folder: folder, model: model, tokens: tokens)
    }

    @Test func foldersAndModelsSumSinceTheStartAndTheGridTakesAll() {
        let uses = [use("/a", 100), use("/a/sub", 50), use("/b", 30, model: "claude-sonnet-4-5-20250929"), use("/a", 999, hoursAgo: 24 * 10)]
        let activity = ClaudeActivity(uses: uses, since: monday.addingTimeInterval(-24 * 3600), calendar: calendar) { $0.hasPrefix("/a") ? "A" : "B" }
        #expect(activity.total == 180)
        #expect(activity.folders == [ClaudeActivity.Share(name: "A", tokens: 150), ClaudeActivity.Share(name: "B", tokens: 30)])
        #expect(activity.models.map(\.name) == ["Opus 5.5", "Sonnet 4.5"])
        #expect(activity.cells.count == 7 * 24)
        #expect(activity.cells.first { $0.day == 0 && $0.hour == 13 }?.tokens == 180)
        #expect(activity.cells.reduce(0) { $0 + $1.tokens } == 180 + 999)
    }

    @Test func pastTheTopTheRestIsOther() {
        let uses = (1 ... 7).map { use("/f\($0)", $0 * 10) }
        let activity = ClaudeActivity(uses: uses, since: .distantPast, calendar: calendar) { $0 }
        #expect(activity.folders.count == ClaudeActivity.topCount)
        #expect(activity.folders.first?.name == "/f7")
        #expect(activity.folders.last == ClaudeActivity.Share(name: "Other", tokens: 10 + 20 + 30))
    }

    @Test(arguments: zip(
        ["claude-opus-5-5", "claude-sonnet-4-5-20250929", "claude-3-5-haiku-20241022", "claude-fable-5-1", "custom"],
        ["Opus 5.5", "Sonnet 4.5", "3.5 Haiku", "Fable 5.1", "Custom"],
    ))
    func modelIdsReadAsNames(id: String, name: String) {
        #expect(ModelName.display(id) == name)
    }

    @Test func foldersTakeTheNamesOfProjectsAndWorktrees() throws {
        var workspace = Workspace()
        let project = workspace.add(folder: "/tmp/kelpie-activity")
        let name = try #require(workspace.project(project)?.name)
        let main = Worktree(path: "/tmp/kelpie-activity", head: "a", branch: "main", isPrunable: false)
        let feature = Worktree(path: "/tmp/kelpie-activity-feature", head: "b", branch: "feature", isPrunable: false)
        workspace.update([main, feature], of: project)
        #expect(workspace.activityName(of: "/tmp/kelpie-activity/Sources") == name)
        #expect(workspace.activityName(of: "/tmp/kelpie-activity-feature") == "\(name) · kelpie-activity-feature")
        #expect(workspace.activityName(of: "/Users/someone/elsewhere") == "elsewhere")
    }
}
