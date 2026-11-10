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

    @Test func projectsAndModelsSumSinceTheStartAndTheGridTakesAll() {
        let uses = [use("/a", 100), use("/a/sub", 50), use("/b", 30, model: "claude-sonnet-4-5-20250929"), use("/a", 999, hoursAgo: 24 * 10)]
        let activity = ClaudeActivity(uses: uses, since: monday.addingTimeInterval(-24 * 3600), calendar: calendar) {
            ClaudeActivity.Place(repo: $0.hasPrefix("/a") ? "A" : "B")
        }
        #expect(activity.total == 180)
        #expect(activity.projects == [ClaudeActivity.Project(name: "A", tokens: 150), ClaudeActivity.Project(name: "B", tokens: 30)])
        #expect(activity.models.map(\.name) == ["Opus 5.5", "Sonnet 4.5"])
        #expect(activity.cells.count == 7 * 24)
        #expect(activity.cells.first { $0.day == 0 && $0.hour == 13 }?.tokens == 180)
        #expect(activity.cells.reduce(0) { $0 + $1.tokens } == 180 + 999)
    }

    @Test func pastTheTopTheRestIsOther() {
        let uses = (1 ... 7).map { use("/f\($0)", $0 * 10) }
        let activity = ClaudeActivity(uses: uses, since: .distantPast, calendar: calendar) { ClaudeActivity.Place(repo: $0) }
        #expect(activity.projects.count == ClaudeActivity.topCount)
        #expect(activity.projects.first?.name == "/f7")
        #expect(activity.projects.last == ClaudeActivity.Project(name: "Other", tokens: 10 + 20 + 30))
    }

    @Test func branchesGroupUnderTheirRepo() {
        let uses = [use("/r/main", 50), use("/r/one", 40), use("/r/two", 30), use("/r/three", 20), use("/elsewhere", 5)]
        let activity = ClaudeActivity(uses: uses, since: .distantPast, calendar: calendar) { folder in
            folder.hasPrefix("/r/") ? ClaudeActivity.Place(repo: "R", branch: String(folder.dropFirst(3))) : ClaudeActivity.Place(repo: "E")
        }
        #expect(activity.projects.map(\.name) == ["R", "E"])
        #expect(activity.projects[0].tokens == 140)
        #expect(activity.projects[0].branches == [
            ClaudeActivity.Share(name: "main", tokens: 50), ClaudeActivity.Share(name: "one", tokens: 40), ClaudeActivity.Share(name: "Other", tokens: 50),
        ])
        #expect(activity.projects[1].branches.isEmpty)
    }

    @Test(arguments: zip(
        ["claude-opus-5-5", "claude-sonnet-4-5-20250929", "claude-3-5-haiku-20241022", "claude-fable-5-1", "custom"],
        ["Opus 5.5", "Sonnet 4.5", "3.5 Haiku", "Fable 5.1", "Custom"],
    ))
    func modelIdsReadAsNames(id: String, name: String) {
        #expect(ModelName.display(id) == name)
    }

    @Test func foldersTakeTheProjectAndBranchOfTheirCheckout() throws {
        var workspace = Workspace()
        let project = workspace.add(folder: "/tmp/kelpie-activity")
        let name = try #require(workspace.project(project)?.name)
        let main = Worktree(path: "/tmp/kelpie-activity", head: "a", branch: "main", isPrunable: false)
        let feature = Worktree(path: "/tmp/kelpie-activity-feature", head: "b", branch: "feature", isPrunable: false)
        workspace.update([main, feature], of: project)
        let place = { (folder: String) in workspace.activityPlace(of: folder, workspaces: "/w") }
        #expect(place("/tmp/kelpie-activity/Sources") == ClaudeActivity.Place(repo: name, branch: "main"))
        #expect(place("/tmp/kelpie-activity-feature") == ClaudeActivity.Place(repo: name, branch: "feature"))
        #expect(place("/w/Kelpie/gone/Sources") == ClaudeActivity.Place(repo: "Kelpie", branch: "gone"))
        #expect(place("/Users/someone/elsewhere") == ClaudeActivity.Place(repo: "elsewhere"))
    }

    @Test func theRecordedBranchWinsOverTheFolder() {
        let uses = [
            TokenUse(hour: monday, folder: "/r", model: "m", tokens: 5, branch: "ACME-1/fix"),
            TokenUse(hour: monday, folder: "/r", model: "m", tokens: 1, branch: "HEAD"),
        ]
        let activity = ClaudeActivity(uses: uses, since: .distantPast, calendar: calendar) { _ in ClaudeActivity.Place(repo: "R", branch: "acme-1-fix") }
        #expect(activity.projects.first?.branches.map(\.name) == ["ACME-1/fix", "acme-1-fix"])
    }
}
