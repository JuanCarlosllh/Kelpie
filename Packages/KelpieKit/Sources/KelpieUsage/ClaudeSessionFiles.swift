import Foundation
import KelpieCore

/// Sums the tokens of each Claude Code reply from its session files, `<config>/projects/<folder>/<session>.jsonl`.
/// The files reach gigabytes, so each is read once and then only from where the last read stopped.
public actor ClaudeSessionFiles: ClaudeActivityReading {
    private struct Key: Hashable {
        let hour: Date
        let folder: String
        let model: String
        let branch: String?
    }

    private struct FileState {
        var offset: UInt64 = 0
        var seen: Set<String> = []
        var tokens: [Key: Int] = [:]
    }

    private let home: String
    private let environment: @Sendable () async -> [String: String]
    private var files: [String: FileState] = [:]

    public init(home: String = NSHomeDirectory(), environment: @escaping @Sendable () async -> [String: String]) {
        self.home = home
        self.environment = environment
    }

    static func folder(environment: [String: String], home: String) -> URL {
        let config = environment[ClaudeLogin.configVariable].flatMap { $0.isEmpty ? nil : $0 } ?? "\(home)/.claude"
        return URL(fileURLWithPath: config).appendingPathComponent("projects")
    }

    public func uses(since: Date) async -> [TokenUse] {
        let root = await Self.folder(environment: environment(), home: home)
        let paths = Self.sessionFiles(in: root, since: since)
        files = files.filter { paths[$0.key] != nil }
        for (path, size) in paths {
            read(path, size: size)
        }
        return files.values.flatMap { state in
            state.tokens.compactMap { key, tokens in
                key.hour >= since ? TokenUse(hour: key.hour, folder: key.folder, model: key.model, tokens: tokens, branch: key.branch) : nil
            }
        }
    }

    private static func sessionFiles(in root: URL, since: Date) -> [String: UInt64] {
        let keys: [URLResourceKey] = [.contentModificationDateKey, .fileSizeKey]
        let manager = FileManager.default
        let folders = (try? manager.contentsOfDirectory(at: root, includingPropertiesForKeys: nil)) ?? []
        var found: [String: UInt64] = [:]
        for folder in folders {
            for file in (try? manager.contentsOfDirectory(at: folder, includingPropertiesForKeys: keys)) ?? [] where file.pathExtension == "jsonl" {
                guard let values = try? file.resourceValues(forKeys: Set(keys)), let modified = values.contentModificationDate,
                      modified >= since, let size = values.fileSize else { continue }
                found[file.path] = UInt64(size)
            }
        }
        return found
    }

    static let chunk = 8 << 20

    /// A file that shrank was rewritten, so it is read again from the start. A line still being written waits for the next read.
    private func read(_ path: String, size: UInt64) {
        var state = files[path] ?? FileState()
        if size < state.offset { state = FileState() }
        defer { files[path] = state }
        guard size > state.offset, let handle = FileHandle(forReadingAtPath: path) else { return }
        defer { try? handle.close() }
        var chunk = Self.chunk
        while state.offset < size {
            let wanted = Int(min(UInt64(chunk), size - state.offset))
            guard (try? handle.seek(toOffset: state.offset)) != nil, let data = try? handle.read(upToCount: wanted), !data.isEmpty else { return }
            guard let end = data.lastIndex(of: UInt8(ascii: "\n")) else {
                if data.count < chunk { return }
                chunk *= 2
                continue
            }
            for line in data[data.startIndex ..< end].split(separator: UInt8(ascii: "\n")) {
                Self.add(Data(line), to: &state)
            }
            state.offset += UInt64(end - data.startIndex + 1)
        }
    }

    private static let marker = Data(#""usage""#.utf8)

    /// A reply spans one line per content block, each with the same id and usage, so only its first line counts.
    private static func add(_ line: Data, to state: inout FileState) {
        guard line.range(of: marker) != nil, let reply = SessionLine.reply(from: line), !state.seen.contains(reply.id) else { return }
        state.seen.insert(reply.id)
        state.tokens[Key(hour: reply.hour, folder: reply.folder, model: reply.model, branch: reply.branch), default: 0] += reply.tokens
    }
}

/// Only the fields that place and count a reply. The text of the conversation is never decoded.
struct SessionLine: Decodable {
    struct Reply: Equatable {
        let id: String
        let hour: Date
        let folder: String
        let model: String
        let tokens: Int
        let branch: String?
    }

    private struct Message: Decodable {
        let id: String?
        let model: String?
        let usage: Usage?
    }

    private struct Usage: Decodable {
        let inputTokens: Int?
        let outputTokens: Int?
        let cacheCreationInputTokens: Int?
    }

    private let type: String?
    private let timestamp: String?
    private let cwd: String?
    private let gitBranch: String?
    private let message: Message?

    static let synthetic = "<synthetic>"

    /// Cache reads cost a tenth of other input and would bury the rest, so they are left out.
    static func reply(from line: Data) -> Reply? {
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        guard let parsed = try? decoder.decode(SessionLine.self, from: line), parsed.type == "assistant",
              let message = parsed.message, let id = message.id, let model = message.model, model != synthetic,
              let usage = message.usage, let folder = parsed.cwd, let date = parsed.timestamp.flatMap(Self.date) else { return nil }
        let tokens = (usage.inputTokens ?? 0) + (usage.outputTokens ?? 0) + (usage.cacheCreationInputTokens ?? 0)
        let hour = Date(timeIntervalSince1970: (date.timeIntervalSince1970 / 3600).rounded(.down) * 3600)
        return Reply(id: id, hour: hour, folder: folder, model: model, tokens: tokens, branch: parsed.gitBranch)
    }

    private static func date(_ text: String) -> Date? {
        (try? Date.ISO8601FormatStyle(includingFractionalSeconds: true).parse(text)) ?? (try? Date.ISO8601FormatStyle().parse(text))
    }
}
