import Foundation

/// One comment as the inspector draws it, whatever the service that holds it.
struct CommentCard: Equatable, Identifiable {
    let id: String
    let author: String
    let avatarURL: URL?
    let detail: String?
    let createdAt: Date
    let body: String
}
