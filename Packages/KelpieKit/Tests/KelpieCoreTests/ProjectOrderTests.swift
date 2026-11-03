import Foundation
import KelpieCore
import Testing

struct ProjectOrderTests {
    private let app = Project(id: ProjectID(rawValue: 1), name: "app10", folder: "/work/app10")
    private let tools = Project(id: ProjectID(rawValue: 2), name: "app2", folder: "/work/app2")
    private let notes = Project(id: ProjectID(rawValue: 3), name: "notes", folder: "/work/notes")
    private let feature = Space.worktree("/w/app10/feature")
    private let fix = Space.worktree("/w/app10/fix")

    private func spaces(of id: ProjectID) -> [Space] {
        id == app.id ? [.project(id), feature, fix] : [.project(id)]
    }

    private func at(_ seconds: Double, waiting: Bool = false) -> SpaceActivity {
        SpaceActivity(state: waiting ? .waiting : .running, latest: Date(timeIntervalSince1970: seconds))
    }

    private func arrange(_ order: ProjectOrder, _ projects: [Project], activity: [Space: SpaceActivity] = [:], pinned: Set<Space> = []) -> [ShownProject] {
        order.arrange(projects, spaces: spaces(of:), activity: activity, pinned: pinned)
    }

    @Test func manualKeepsTheUserOrderAndShowsEverySpace() {
        #expect(arrange(.manual, [notes, app, tools]) == [
            ShownProject(project: notes, spaces: nil),
            ShownProject(project: app, spaces: nil),
            ShownProject(project: tools, spaces: nil),
        ])
    }

    @Test func dateAddedPutsTheNewestProjectFirstBecauseIDsOnlyGrow() {
        #expect(arrange(.added, [app, notes, tools]).map(\.project) == [notes, tools, app])
    }

    @Test func nameFollowsFinderSoNumbersCompareByValueAndEqualNamesKeepTheirAge() {
        let older = Project(id: ProjectID(rawValue: 4), name: "web", folder: "/a/web")
        let newer = Project(id: ProjectID(rawValue: 5), name: "web", folder: "/b/web")

        #expect(arrange(.name, [newer, notes, app, older, tools]).map(\.project) == [tools, app, notes, older, newer])
    }

    @Test func aWaitingAgentOutranksANewerChangeBecauseItBlocksOnTheUser() {
        let shown = arrange(.activity, [notes, tools], activity: [.project(notes.id): at(1000, waiting: true), .project(tools.id): at(2000)])

        #expect(shown.map(\.project) == [notes, tools])
    }

    @Test func aLongRunSinksBelowARecentFinishBecauseOnlyAStateChangeCountsAsActivity() {
        let shown = arrange(.activity, [notes, tools], activity: [.project(notes.id): at(1000), .project(tools.id): at(5000)])

        #expect(shown.map(\.project) == [tools, notes])
    }

    @Test func activityShowsOnlyTheSpacesWithAgentsAndDropsProjectsWithNone() {
        let shown = arrange(.activity, [app, notes, tools], activity: [feature: at(1000)])

        #expect(shown == [ShownProject(project: app, spaces: [feature])])
    }

    @Test func aProjectRanksByItsBestSpaceAndOrdersItsSpacesTheSameWay() {
        let activity = [.project(app.id): at(3000), fix: at(500, waiting: true), feature: at(2000), .project(notes.id): at(4000)]

        #expect(arrange(.activity, [notes, app], activity: activity) == [
            ShownProject(project: app, spaces: [fix, .project(app.id), feature]),
            ShownProject(project: notes, spaces: [.project(notes.id)]),
        ])
    }

    @Test func pinnedSpacesFollowEverySpaceWithAnAgentSoTheSelectionKeepsItsRow() {
        let shown = arrange(.activity, [tools, app, notes], activity: [feature: at(1000)], pinned: [.project(app.id), .project(tools.id)])

        #expect(shown == [
            ShownProject(project: app, spaces: [feature, .project(app.id)]),
            ShownProject(project: tools, spaces: [.project(tools.id)]),
        ])
    }

    @Test func equalActivityFallsBackToTheProjectIDAndThenTheOrderOfSpaces() {
        let activity = [fix: at(1000), .project(app.id): at(1000), .project(notes.id): at(1000)]

        #expect(arrange(.activity, [notes, app], activity: activity) == [
            ShownProject(project: app, spaces: [.project(app.id), fix]),
            ShownProject(project: notes, spaces: [.project(notes.id)]),
        ])
    }

    @Test func theModeArgumentIsRequiredAndMustBeOneOfTheFour() throws {
        #expect(try ProjectOrder.target(in: ["mode": "activity"]) == .activity)
        #expect(throws: CommandError.invalidArguments("mode is required")) { try ProjectOrder.target(in: [:]) }
        #expect(throws: CommandError.invalidArguments("mode must be one of manual, activity, added, name")) {
            try ProjectOrder.target(in: ["mode": "size"])
        }
        #expect(throws: CommandError.invalidArguments("unknown argument project")) {
            try ProjectOrder.target(in: ["mode": "name", "project": "1"])
        }
    }
}
