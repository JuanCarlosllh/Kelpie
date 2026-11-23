import Foundation

/// Keeps an image the user pasted into a conversation where Claude Code can read it, and answers its path.
public protocol ImageSaving: Sendable {
    func save(_ data: Data, fileExtension: String) throws -> String
}
