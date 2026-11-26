import Foundation
import KelpieCore

/// Claude Code keeps each subagent's transcript in `<session>/subagents`, with a meta file that names the tool call that launched it.
/// A forked skill's meta names no call, so the agent ID in the file's name stands for it.
struct SubagentFiles {
    private struct Meta: Decodable {
        let toolUseId: String?
        let finished: Bool?
    }

    private var transcripts: [String: URL] = [:]
    private(set) var finished: Set<String> = []
    /// Grows whenever a subagent writes, so a poll notices a new step while the session's own file stays the same.
    private(set) var bytes: UInt64 = 0

    static let tail = 64 << 10

    init(session path: String) {
        let folder = URL(fileURLWithPath: path).deletingPathExtension().appending(path: "subagents")
        let names = (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []
        for name in names where name.hasSuffix(".meta.json") {
            let meta = folder.appending(path: name)
            guard let data = try? Data(contentsOf: meta), let decoded = try? JSONDecoder().decode(Meta.self, from: data) else { continue }
            let stem = String(name.dropLast(".meta.json".count))
            let id = decoded.toolUseId ?? String(stem.dropFirst("agent-".count))
            let transcript = folder.appending(path: stem + ".jsonl")
            transcripts[id] = transcript
            if decoded.finished == true { finished.insert(id) }
            let size = (try? FileManager.default.attributesOfItem(atPath: transcript.path)[.size] as? NSNumber)?.uint64Value ?? 0
            bytes += size + UInt64(data.count)
        }
    }

    func steps(of ids: Set<String>) -> [String: String] {
        var steps: [String: String] = [:]
        for id in ids {
            if let file = transcripts[id], let step = Self.step(inFile: file) { steps[id] = step }
        }
        return steps
    }

    /// The last tool the subagent called, or nothing while it writes its answer.
    static func step(inFile file: URL) -> String? {
        guard let handle = try? FileHandle(forReadingFrom: file) else { return nil }
        defer { try? handle.close() }
        guard let size = try? handle.seekToEnd() else { return nil }
        let start = size > UInt64(tail) ? size - UInt64(tail) : 0
        guard (try? handle.seek(toOffset: start)) != nil, let data = try? handle.readToEnd() else { return nil }
        for line in data.split(separator: UInt8(ascii: "\n")).reversed() {
            guard let entry = try? JSONSerialization.jsonObject(with: Data(line)) as? [String: Any], entry["type"] as? String == "assistant",
                  let blocks = (entry["message"] as? [String: Any])?["content"] as? [[String: Any]] else { continue }
            guard let call = blocks.last(where: { $0["type"] as? String == "tool_use" }), let name = call["name"] as? String else { return nil }
            let input = (call["input"] as? [String: Any])?.compactMapValues { $0 as? String } ?? [:]
            return ToolCall(name: name, input: input).label
        }
        return nil
    }
}
