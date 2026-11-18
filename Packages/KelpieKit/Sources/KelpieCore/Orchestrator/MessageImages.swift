import Foundation

/// Images reach the orchestrator as lines naming their files, in the form Claude Code writes pasted images into its transcript.
public enum MessageImages {
    private static let prefix = "[Image: source: "

    public static func compose(_ text: String, images: [String]) -> String {
        let lines = images.map { "\(prefix)\($0)]" }
        let body = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return ([body].filter { !$0.isEmpty } + [lines.joined(separator: "\n")].filter { !$0.isEmpty }).joined(separator: "\n\n")
    }

    /// Only the lines that close the message count, so a line the user typed in the middle stays text.
    public static func split(_ text: String) -> (text: String, images: [String]) {
        var lines = text.components(separatedBy: "\n")
        var images: [String] = []
        while let last = lines.last {
            let line = last.trimmingCharacters(in: .whitespaces)
            if line.isEmpty, !images.isEmpty {
                lines.removeLast()
            } else if line.hasPrefix(prefix), line.hasSuffix("]"), line.count > prefix.count + 1 {
                images.insert(String(line.dropFirst(prefix.count).dropLast()), at: 0)
                lines.removeLast()
            } else {
                break
            }
        }
        return images.isEmpty ? (text, []) : (lines.joined(separator: "\n"), images)
    }
}
