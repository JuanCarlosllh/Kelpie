import Foundation
import KelpieSession
import Testing

/// Pushes 40 MB of text lines through a session host to a relay and prints how long it took and the processor time the host
/// used. It runs only with `KELPIE_BENCH=1`. The reader keeps up, so the host never falls back to a snapshot.
@Suite(.serialized)
struct SessionThroughputBenchmark {
    private static let megabytes = 40

    /// The slow reader searches far more of each frame, so it falls behind and the host has to queue for it.
    @Test(.enabled(if: ProcessInfo.processInfo.environment["KELPIE_BENCH"] != nil), arguments: [64, 4096])
    func output(searching tail: Int) throws {
        let line = "the worker finished its review and pushed a commit that renames the reader so the window keeps its rows"
        let host = try HostFixture.start(
            command: "sleep 1; yes '\(line)' | head -c \(Self.megabytes << 20); echo; echo marker-done; exec sleep 300", cols: 120, rows: 40,
        )
        defer { host.end() }
        let client = try host.client()
        defer { client.close() }
        client.hello(cols: 120, rows: 40)

        let start = ContinuousClock.now
        let bytes = Self.read(client, until: "marker-done", tail: tail)
        let wall = ContinuousClock.now - start - .seconds(1)
        print("BENCH session reader=\(tail == 64 ? "fast" : "slow") megabytes=\(bytes >> 20) wall=\(wall) host-cpu=\(Self.processorTime(of: host.pid))")
    }

    /// A second relay gets the screen and the scrollback as one snapshot, as every tab does when the app starts again.
    @Test(.enabled(if: ProcessInfo.processInfo.environment["KELPIE_BENCH"] != nil))
    func reattach() throws {
        let line = "the worker finished its review and pushed a commit that renames the reader so the window keeps its rows"
        let host = try HostFixture.start(
            command: "sleep 1; yes '\(line)' | head -c \(Self.megabytes << 20); echo; echo marker-done; exec sleep 300", cols: 120, rows: 40,
        )
        defer { host.end() }
        let first = try host.client()
        first.hello(cols: 120, rows: 40)
        _ = Self.read(first, until: "marker-done")
        first.close()

        let second = try host.client()
        defer { second.close() }
        let start = ContinuousClock.now
        second.hello(cols: 120, rows: 40)
        let bytes = Self.read(second, until: "marker-done", tail: 4096)
        print("BENCH session reattach megabytes=\(bytes >> 20) wall=\(ContinuousClock.now - start)")
    }

    /// Only the last `tail` bytes of a frame are searched, so the reader stays cheap and the host is what the run times.
    private static func read(_ client: SessionClient, until marker: String, tail: Int = 64) -> Int {
        var bytes = 0
        var seen = 0
        var isDone = false
        client.frames(timeout: .seconds(180)) { frames in
            for case let .output(chunk) in frames[seen...] {
                bytes += chunk.count
                isDone = isDone || String(bytes: chunk.suffix(tail), encoding: .utf8)?.contains(marker) == true
            }
            seen = frames.count
            return isDone
        }
        return bytes
    }

    private static func processorTime(of pid: pid_t) -> String {
        let process = Process()
        let pipe = Pipe()
        process.executableURL = URL(fileURLWithPath: "/bin/ps")
        process.arguments = ["-o", "time=", "-p", String(pid)]
        process.standardOutput = pipe
        try? process.run()
        process.waitUntilExit()
        return String(data: pipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "?"
    }
}
