import Foundation
import KelpieCore
@testable import KelpieUI
import Testing

struct IssueSectionContentTests {
    private static let locale = Locale(identifier: "en_US")

    private static func summary(_ key: String, _ category: IssueStatusCategory = .toDo) -> IssueSummary {
        IssueSummary(key: key, title: key, status: IssueStatus(name: "S", category: category), typeName: nil, typeIcon: nil, url: nil)
    }

    private static func comment(_ id: String, created: TimeInterval, updated: TimeInterval? = nil) -> IssueComment {
        IssueComment(
            id: id, author: IssuePerson(name: "Ana", avatarURL: nil), body: "Hi",
            created: Date(timeIntervalSince1970: created), updated: updated.map(Date.init(timeIntervalSince1970:)), url: nil,
        )
    }

    // Catches: empty fields drawn as blank rows, or an unassigned issue hiding who should pick it up
    @Test func onlyFieldsWithValuesShowAndNobodyReadsUnassigned() {
        var details = IssueDetails(summary: Self.summary("ACME-1"))
        details.team = "Platform"
        details.labels = ["a", "b"]
        let content = IssueSectionContent(details, service: "Jira", locale: Self.locale)
        #expect(content.facts.map(\.label) == ["Assignee", "Team", "Labels"])
        #expect(content.facts.map(\.value) == [.none("Unassigned"), .text("Platform"), .text("a, b")])
        #expect(content.description == nil && content.subtaskProgress == nil)
    }

    // Catches: facts listed in the reply's order rather than by what a developer needs first
    @Test func factsFollowAFixedOrder() {
        var details = IssueDetails(summary: Self.summary("ACME-1"))
        details.reporter = IssuePerson(name: "Bo", avatarURL: nil)
        details.updated = Date(timeIntervalSince1970: 0)
        details.assignee = IssuePerson(name: "Ana", avatarURL: nil)
        details.dueDate = Date(timeIntervalSince1970: 1_791_590_400)
        details.priority = "High"
        details.sprint = "Sprint 42"
        let content = IssueSectionContent(details, service: "Jira", locale: Self.locale)
        #expect(content.facts.map(\.label) == ["Assignee", "Priority", "Sprint", "Due", "Reporter", "Updated"])
        #expect(content.facts[3].value == .text("Oct 10, 2026"))
    }

    // Catches: progress that counts every subtask, or more comments not pointing to the tracker
    @Test func progressCountsDoneSubtasksAndOlderCommentsPointToTheTracker() {
        var details = IssueDetails(summary: Self.summary("ACME-1"))
        details.subtasks = [Self.summary("ACME-2", .done), Self.summary("ACME-3", .inProgress), Self.summary("ACME-4")]
        details.comments = [Self.comment("2", created: 1000, updated: 1030), Self.comment("1", created: 0, updated: 500)]
        details.commentCount = 3
        let content = IssueSectionContent(details, service: "Jira", locale: Self.locale)
        #expect(content.subtaskProgress == "1/3")
        #expect(content.comments.map(\.id) == ["2", "1"])
        #expect(content.comments.map(\.detail) == [nil, "Edited"])
        #expect(content.moreComments == "1 older comment on Jira")
    }

    @Test func eachStatusCategoryHasItsOwnSymbolAndTint() {
        let categories: [IssueStatusCategory] = [.toDo, .inProgress, .done, .unknown]
        #expect(Set(categories.map(IssueSectionContent.symbol(of:))).count == 4)
        #expect(categories.map(IssueSectionContent.tint(of:)) == [.gray, .blue, .green, .gray])
    }
}

struct IssueSectionContentEdgeTests {
    private let english = Locale(identifier: "en_US")

    private func details(_ edit: (inout IssueDetails) -> Void) -> IssueDetails {
        var details = IssueDetails(summary: IssueSummary(
            key: "ACME-1", title: "t", status: IssueStatus(name: "To Do", category: .toDo), typeName: nil, typeIcon: nil, url: nil,
        ))
        edit(&details)
        return details
    }

    // Catches: a due date shifts a day in a zone east of UTC, when the local calendar day is used
    @Test func aDueDateKeepsItsDayLateInTheUTCDay() {
        let late = Date(timeIntervalSince1970: 1_773_532_800 + 23 * 3600 + 59 * 60)
        let content = IssueSectionContent(details { $0.dueDate = late }, service: "Jira", locale: english)
        #expect(content.facts.first { $0.label == "Due" }?.value == .text("Mar 15, 2026"))
    }

    // Catches: the older-comments line says "2 older comments" for one, counts wrong, or shows a negative count
    @Test func olderCommentsLineCountsAndPluralises() {
        let ana = IssuePerson(name: "Ana", avatarURL: nil)
        let comments = ["1", "2"].map {
            IssueComment(id: $0, author: ana, body: "x", created: Date(timeIntervalSince1970: 0), updated: nil, url: nil)
        }
        func line(total: Int) -> String? {
            IssueSectionContent(details { $0.comments = comments; $0.commentCount = total }, service: "Jira").moreComments
        }
        #expect(line(total: 5) == "3 older comments on Jira")
        #expect(line(total: 3) == "1 older comment on Jira")
        #expect(line(total: 2) == nil)
        #expect(line(total: 0) == nil)
    }
}
