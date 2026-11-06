import Foundation
import KelpieCore

/// The text of the Issue section, built once so the view and the tests read the same words.
struct IssueSectionContent: Equatable {
    enum Value: Equatable {
        case text(String)
        case person(IssuePerson)
        /// A value that says nothing is set, drawn dimmed.
        case none(String)
    }

    struct Fact: Equatable, Identifiable {
        let label: String
        let value: Value
        var id: String { label }
    }

    let facts: [Fact]
    let description: String?
    let subtaskProgress: String?
    let comments: [CommentCard]
    let moreComments: String?

    init(_ details: IssueDetails, service: String, locale: Locale = .autoupdatingCurrent) {
        let day = Self.dayStyle(locale)
        let date = Date.FormatStyle(date: .abbreviated, time: .omitted).locale(locale)
        let list = { (items: [String]) in items.isEmpty ? nil : items.joined(separator: ", ") }
        let rows: [(String, Value?)] = [
            ("Assignee", details.assignee.map(Value.person) ?? .none("Unassigned")),
            ("Team", details.team.map(Value.text)),
            ("Priority", details.priority.map(Value.text)),
            ("Sprint", details.sprint.map(Value.text)),
            ("Due", details.dueDate.map { .text($0.formatted(day)) }),
            ("Labels", list(details.labels).map(Value.text)),
            ("Components", list(details.components).map(Value.text)),
            ("Fix Versions", list(details.fixVersions).map(Value.text)),
            ("Resolution", details.resolution.map(Value.text)),
            ("Reporter", details.reporter.map(Value.person)),
            ("Created", details.created.map { .text($0.formatted(date)) }),
            ("Updated", details.updated.map { .text($0.formatted(date)) }),
        ]
        facts = rows.compactMap { label, value in value.map { Fact(label: label, value: $0) } }
        description = details.description.isEmpty ? nil : details.description
        let done = details.subtasks.filter { $0.status.category == .done }.count
        subtaskProgress = details.subtasks.isEmpty ? nil : "\(done)/\(details.subtasks.count)"
        comments = details.comments.map { comment in
            let isEdited = comment.updated.map { $0.timeIntervalSince(comment.created) > 60 } ?? false
            return CommentCard(
                id: comment.id,
                author: comment.author.name,
                avatarURL: comment.author.avatarURL,
                detail: isEdited ? "Edited" : nil,
                createdAt: comment.created,
                body: comment.body,
            )
        }
        let more = details.commentCount - details.comments.count
        moreComments = more > 0 ? "\(more) older \(more == 1 ? "comment" : "comments") on \(service)" : nil
    }

    /// A due date is a day, not an instant, so it reads the same in every time zone.
    private static func dayStyle(_ locale: Locale) -> Date.FormatStyle {
        var style = Date.FormatStyle(date: .abbreviated, time: .omitted).locale(locale)
        style.timeZone = TimeZone(identifier: "UTC") ?? .gmt
        return style
    }

    static func symbol(of category: IssueStatusCategory) -> String {
        switch category {
        case .toDo: "circle"
        case .inProgress: "circle.lefthalf.filled"
        case .done: "checkmark.circle.fill"
        case .unknown: "circle.dashed"
        }
    }

    static func tint(of category: IssueStatusCategory) -> StatusTint {
        switch category {
        case .toDo, .unknown: .gray
        case .inProgress: .blue
        case .done: .green
        }
    }
}
