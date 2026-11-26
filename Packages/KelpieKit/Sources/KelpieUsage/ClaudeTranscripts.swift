import Foundation
import KelpieCore

/// Finds the session file as `ClaudeSessionFiles` does and reads only its tail, doubling the window until a reply shows.
public struct ClaudeTranscripts: TranscriptReading {
    /// Replaces `CLAUDE_CONFIG_DIR` where Kelpie reads transcripts, so `make smoke` never touches the user's own Claude Code folder.
    public static let configOverrideKey = "KELPIE_CLAUDE_CONFIG"
    static let window = 256 << 10
    static let limit = 32 << 20

    private let home: String
    private let environment: @Sendable () async -> [String: String]

    public init(home: String = NSHomeDirectory(), environment: @escaping @Sendable () async -> [String: String]) {
        self.home = home
        self.environment = environment
    }

    public func lastMessage(of agentSession: String) async -> String? {
        guard agentSession.wholeMatch(of: /[A-Za-z0-9-]{1,64}/) != nil else { return nil }
        let root = await ClaudeSessionFiles.folder(environment: environment(), home: home)
        guard let file = ClaudeSessionFiles.sessionFiles(named: [agentSession], in: root)[agentSession] else { return nil }
        return Self.lastMessage(inFile: file.path)
    }

    /// The last 8 MiB at most, which holds many hours of an orchestrator's conversation, without the line it cuts.
    /// The size it answers counts the subagents' files too, so a subagent's new step reads the conversation again.
    public func conversation(of agentSession: String, after size: UInt64?, hidingKelpie: Bool) async -> ConversationRead {
        guard agentSession.wholeMatch(of: /[A-Za-z0-9-]{1,64}/) != nil else { return .missing }
        let root = await ClaudeSessionFiles.folder(environment: environment(), home: home)
        guard let file = ClaudeSessionFiles.sessionFiles(named: [agentSession], in: root)[agentSession] else { return .missing }
        return Self.conversation(inFile: file.path, after: size, hidingKelpie: hidingKelpie)
    }

    static let conversationWindow = 8 << 20

    static func conversation(inFile path: String, after known: UInt64?, hidingKelpie: Bool = false) -> ConversationRead {
        guard let handle = FileHandle(forReadingAtPath: path) else { return .missing }
        defer { try? handle.close() }
        guard let size = try? handle.seekToEnd() else { return .missing }
        let subagents = SubagentFiles(session: path)
        if size + subagents.bytes == known { return .unchanged }
        let start = size > UInt64(conversationWindow) ? size - UInt64(conversationWindow) : 0
        guard (try? handle.seek(toOffset: start)) != nil, let data = try? handle.read(upToCount: Int(size - start)) else { return .missing }
        var lines = data.split(separator: UInt8(ascii: "\n")).map { Data($0) }
        if start > 0, !lines.isEmpty { lines.removeFirst() }
        let items = Conversation.entries(from: lines, hidingKelpie: hidingKelpie)
        let running = Set(items.subagentRuns.filter(\.isRunning).flatMap(\.keys))
        let entries = items.withProgress(steps: subagents.steps(of: running), finished: subagents.finished)
        return .read(entries, size: size + subagents.bytes, context: Conversation.context(from: lines))
    }

    static func lastMessage(inFile path: String, window: Int = window) -> String? {
        guard let handle = FileHandle(forReadingAtPath: path) else { return nil }
        defer { try? handle.close() }
        guard let size = try? handle.seekToEnd(), size > 0 else { return nil }
        var length = UInt64(window)
        while true {
            let start = size > length ? size - length : 0
            guard (try? handle.seek(toOffset: start)) != nil, let data = try? handle.read(upToCount: Int(size - start)) else { return nil }
            var lines = data.split(separator: UInt8(ascii: "\n"))
            if start > 0, !lines.isEmpty { lines.removeFirst() }
            if let message = lastReply(in: lines) { return message }
            guard start > 0, length < UInt64(limit) else { return nil }
            length *= 2
        }
    }

    private static let marker = Data(#""assistant""#.utf8)

    /// A reply spans one line per content block with the same message ID, so its text blocks are joined.
    private static func lastReply(in lines: [Data]) -> String? {
        let replies = lines.lazy.reversed().filter { $0.range(of: marker) != nil }.compactMap(TranscriptLine.reply(from:))
        guard let last = replies.first(where: { !$0.texts.isEmpty }) else { return nil }
        let texts = lines.compactMap { line in
            line.range(of: marker) == nil ? nil : TranscriptLine.reply(from: line).flatMap { $0.id == last.id ? $0.texts : nil }
        }
        return texts.flatMap(\.self).joined(separator: "\n\n")
    }
}

/// Only the type, the side chain mark and the text blocks of a line are decoded.
private struct TranscriptLine: Decodable {
    struct Reply {
        let id: String
        let texts: [String]
    }

    private struct Message: Decodable {
        let id: String?
        let content: [Block]?
    }

    private struct Block: Decodable {
        let type: String
        let text: String?
    }

    private let type: String?
    private let isSidechain: Bool?
    private let message: Message?

    static func reply(from line: Data) -> Reply? {
        guard let parsed = try? JSONDecoder().decode(TranscriptLine.self, from: line), parsed.type == "assistant", parsed.isSidechain != true,
              let message = parsed.message, let id = message.id else { return nil }
        let texts = (message.content ?? []).compactMap { $0.type == "text" ? $0.text : nil }.filter { !$0.isEmpty }
        return Reply(id: id, texts: texts)
    }
}
