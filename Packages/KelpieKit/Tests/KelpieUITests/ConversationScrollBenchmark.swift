import AppKit
import KelpieCore
@testable import KelpieUI
import SwiftUI
import Testing

private let environment = ProcessInfo.processInfo.environment

/// Scrolls a long conversation in a real window and prints how long the main thread was busy per frame. It runs only with a switch:
/// `KELPIE_BENCH=1` prints the frame times, `KELPIE_BENCH_SHOTS=<folder>` writes what the list shows as PNG files, in the light
/// appearance with `KELPIE_BENCH_LIGHT=1`, and
/// `KELPIE_BENCH_HOLD=<seconds>` with `KELPIE_BENCH_PID=<file>` keeps scrolling after the run so `sample` can watch the process.
@MainActor
struct ConversationScrollBenchmark {
    @Test(.enabled(if: environment["KELPIE_BENCH"] != nil), arguments: ["text", "complex"])
    func scroll(_ scenario: String) {
        let model = WorkspaceModel()
        let bench = ScrollBench(model: model)
        defer { bench.close() }

        let entries = ConversationFixture.entries(scenario, turns: 150)
        let load = bench.busy { model.orchestratorConversation.state = .items(entries) }
        bench.settle()
        print("BENCH \(scenario) entries=\(entries.count) load=\(ScrollBench.ms(load)) height=\(Int(bench.documentHeight))")

        for (name, step) in [("fling-up", -90.0), ("fling-down", 90.0), ("slow-up", -12.0), ("slow-down", 12.0)] {
            let frames = bench.scroll(by: step, frames: step.magnitude > 50 ? 700 : 500)
            print("BENCH \(scenario) \(name) \(ScrollBench.summary(of: frames)) \(bench.slowReport())")
        }

        let reread = ConversationFixture.entries(scenario, turns: 151)
        bench.scrollToEnd()
        print("BENCH \(scenario) append=\(ScrollBench.ms(bench.busy { model.orchestratorConversation.state = .items(reread) }))")

        if let seconds = environment["KELPIE_BENCH_HOLD"].flatMap(Double.init) {
            try? "\(ProcessInfo.processInfo.processIdentifier)".write(
                toFile: environment["KELPIE_BENCH_PID"] ?? "/dev/null",
                atomically: false,
                encoding: .utf8,
            )
            let end = Date().addingTimeInterval(seconds)
            var step = -90.0
            while Date() < end, !bench.scroll(by: step, frames: 200).isEmpty {
                step = -step
            }
        }
    }

    @Test(.enabled(if: environment["KELPIE_BENCH_SHOTS"] != nil), arguments: ["text", "complex", "gallery"])
    func shots(_ scenario: String) async throws {
        let model = WorkspaceModel()
        let bench = ScrollBench(model: model)
        defer { bench.close() }
        bench.window.appearance = NSAppearance(named: environment["KELPIE_BENCH_LIGHT"] == nil ? .darkAqua : .aqua)
        if scenario == "gallery" {
            model.conversationJira = ConversationFixture.jira
            model.conversationGitHub = ConversationFixture.gitHub
        }
        model.orchestratorConversation.state = .items(ConversationFixture.entries(scenario, turns: 12))
        bench.settle()
        for (index, step) in [0.0, -700, -1500, -2600, -3400, -4200].enumerated() {
            _ = bench.scroll(by: step, frames: 1)
            bench.settle()
            let png = try await WindowRender.png(of: bench.window)
            try png.write(to: URL(fileURLWithPath: "\(environment["KELPIE_BENCH_SHOTS"] ?? "")/\(scenario)-\(index).png"))
        }
        if scenario == "gallery" { try await cardShots(appearance: bench.window.appearance) }
    }

    private func cardShots(appearance: NSAppearance?) async throws {
        let key = JiraIssueKey("KEL-12")!
        var details = IssueDetails(summary: IssueSummary(
            key: "KEL-12", title: "Fix the login timeout", status: IssueStatus(name: "In Progress", category: .inProgress),
            typeName: "Bug", typeIcon: nil, url: nil,
        ))
        details.assignee = IssuePerson(name: "Alice Doe", avatarURL: nil)
        details.priority = "High"
        details.updated = Date(timeIntervalSinceNow: -7200)
        let jira = ChipCardModel(card: .jira(key, ConversationFixture.jira.issues[key]!))
        jira.details = details
        jira.isLoading = false
        let number = GitHubNumber(owner: "acme", repository: "kelpie", number: 412)
        let gitHub = ChipCardModel(card: .gitHub("acme/kelpie#412", ConversationFixture.gitHub[number]!))
        for (name, model) in [("card-jira", jira), ("card-github", gitHub)] {
            let host = NSHostingView(rootView: ChipCardView(model: model) { _ in }.background(Color(nsColor: .windowBackgroundColor)))
            let bench = ScrollBench(content: host, size: host.fittingSize)
            defer { bench.close() }
            bench.window.appearance = appearance
            bench.settle()
            let png = try await WindowRender.png(of: bench.window)
            try png.write(to: URL(fileURLWithPath: "\(environment["KELPIE_BENCH_SHOTS"] ?? "")/\(name).png"))
        }
    }
}

/// A window that shows a view as the app hosts it, and a run loop observer pair that times what the main thread does between waits.
@MainActor
final class ScrollBench {
    /// A frame of a 120 Hz display.
    static let frame = 1.0 / 120

    let window: NSWindow
    private var busyTime = 0.0
    private var woke: CFAbsoluteTime?
    private var observers: [CFRunLoopObserver] = []
    private var phases: [String: Double] = [:]
    private var slow: [String: Double] = [:]
    private var slowFrames = 0
    private var all: [String: Double] = [:]
    private var cpu = 0.0

    convenience init(model: WorkspaceModel) {
        let host = NSHostingView(rootView: ConversationView(model: model, session: model.orchestratorConversation, place: .orchestrator))
        host.sizingOptions = []
        host.safeAreaRegions = []
        self.init(content: host)
    }

    init(content: NSView, size: NSSize = NSSize(width: 1100, height: 820)) {
        _ = NSApplication.shared
        window = NSWindow(contentRect: NSRect(origin: .zero, size: size), styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = content
        window.orderBack(nil)
        observe()
        settle()
    }

    static func ms(_ seconds: Double) -> String {
        String(format: "%.1fms", seconds * 1000)
    }

    static func summary(of frames: [Double]) -> String {
        let sorted = frames.sorted()
        func percentile(_ fraction: Double) -> String {
            ms(sorted[min(sorted.count - 1, Int(Double(sorted.count) * fraction))])
        }
        let over8 = frames.count { $0 > frame }
        let over16 = frames.count { $0 > 2 * frame }
        return "frames=\(frames.count) total=\(ms(frames.reduce(0, +))) p50=\(percentile(0.5)) p95=\(percentile(0.95)) p99=\(percentile(0.99))"
            + " max=\(ms(sorted.last ?? 0)) over8ms=\(over8) over16ms=\(over16)"
    }

    func close() {
        observers.forEach { CFRunLoopRemoveObserver(CFRunLoopGetMain(), $0, .commonModes) }
        window.orderOut(nil)
    }

    private func observe() {
        let wakes = CFRunLoopActivity.afterWaiting.rawValue | CFRunLoopActivity.entry.rawValue
        let start = CFRunLoopObserverCreateWithHandler(nil, wakes, true, .min) { [weak self] _, _ in
            MainActor.assumeIsolated { self?.woke = CFAbsoluteTimeGetCurrent() }
        }
        let sleeps = CFRunLoopActivity.beforeWaiting.rawValue | CFRunLoopActivity.exit.rawValue
        let stop = CFRunLoopObserverCreateWithHandler(nil, sleeps, true, .max) { [weak self] _, _ in
            MainActor.assumeIsolated {
                guard let self, let woke = self.woke else { return }
                self.busyTime += CFAbsoluteTimeGetCurrent() - woke
                self.woke = nil
            }
        }
        for observer in [start, stop].compactMap(\.self) {
            CFRunLoopAddObserver(CFRunLoopGetMain(), observer, .commonModes)
            observers.append(observer)
        }
    }

    /// The main thread's busy time for `change` and the layout, display and commit it causes.
    func busy(spinning seconds: Double = 0.006, _ change: () -> Void) -> Double {
        busyTime = 0
        let start = CFAbsoluteTimeGetCurrent()
        change()
        let changed = CFAbsoluteTimeGetCurrent()
        window.contentView?.layoutSubtreeIfNeeded()
        let laidOut = CFAbsoluteTimeGetCurrent()
        window.displayIfNeeded()
        CATransaction.flush()
        let drawn = CFAbsoluteTimeGetCurrent()
        CFRunLoopRunInMode(.defaultMode, seconds, false)
        phases = ["change": changed - start, "layout": laidOut - changed, "draw": drawn - laidOut, "later": busyTime]
        return drawn - start + busyTime
    }

    func settle() {
        for _ in 0 ..< 40 {
            CFRunLoopRunInMode(.defaultMode, 0.01, false)
        }
    }

    /// Where the frames over 8 ms spent their time, then where all frames did, in milliseconds, since the last report. `cpu` is the
    /// main thread's processor time for the scroll, which a busy machine stretches far less than it stretches the frame times.
    func slowReport() -> String {
        defer {
            slow = [:]
            all = [:]
            slowFrames = 0
            cpu = 0
        }
        func parts(_ times: [String: Double]) -> String {
            times.keys.sorted().map { String(format: " %@=%.0f", $0, (times[$0] ?? 0) * 1000) }.joined()
        }
        return "slow=\(slowFrames)" + parts(slow) + " all:" + parts(all) + String(format: " cpu=%.0f", cpu * 1000)
    }

    private static func processorTime() -> Double {
        var time = timespec()
        clock_gettime(CLOCK_THREAD_CPUTIME_ID, &time)
        return Double(time.tv_sec) + Double(time.tv_nsec) / 1e9
    }

    private var scrollView: NSScrollView? {
        var best: NSScrollView?
        var queue = window.contentView.map { [$0] } ?? []
        while let view = queue.popLast() {
            if let scroll = view as? NSScrollView, scroll.frame.height > (best?.frame.height ?? 0) { best = scroll }
            queue += view.subviews
        }
        return best
    }

    var documentHeight: Double {
        Double(scrollView?.documentView?.frame.height ?? 0)
    }

    func scrollToEnd() {
        guard let scrollView, let document = scrollView.documentView else { return }
        let clip = scrollView.contentView
        clip.scroll(to: NSPoint(x: 0, y: document.isFlipped ? document.frame.height - clip.bounds.height : 0))
        scrollView.reflectScrolledClipView(clip)
        settle()
    }

    /// Moves the content `step` points per frame, where a negative step goes back in time, and answers each frame's busy time.
    func scroll(by step: Double, frames: Int) -> [Double] {
        guard let scrollView, let document = scrollView.documentView else { return [] }
        let clip = scrollView.contentView
        var times: [Double] = []
        let started = Self.processorTime()
        defer { cpu += Self.processorTime() - started }
        for _ in 0 ..< frames {
            let limit = max(0, document.frame.height - clip.bounds.height)
            let target = min(max(clip.bounds.origin.y + (document.isFlipped ? step : -step), 0), limit)
            guard target != clip.bounds.origin.y else { break }
            let time = busy {
                clip.scroll(to: NSPoint(x: clip.bounds.origin.x, y: target))
                scrollView.reflectScrolledClipView(clip)
            }
            times.append(time)
            for (name, part) in phases { all[name, default: 0] += part }
            guard time > Self.frame else { continue }
            slowFrames += 1
            for (name, part) in phases { slow[name, default: 0] += part }
        }
        return times
    }
}

/// Conversations shaped like the orchestrator's: short questions, and replies that run long or carry tables, code and lists.
enum ConversationFixture {
    private static let words = """
    the worker finished its review and pushed a commit that renames the reader so the window keeps its rows when the transcript slides \
    past earlier lines while the orchestrator waits for the checks to pass before it asks you to approve the merge of the pull request
    """.split(separator: " ").map(String.init)

    static func entries(_ scenario: String, turns: Int) -> [ConversationEntry] {
        if scenario == "gallery" { return Conversation.markingTurns(gallery) }
        return Conversation.markingTurns((0 ..< turns).flatMap { scenario == "text" ? longText($0) : complex($0) })
    }

    static let jira = ConversationJira(site: "acme.atlassian.net", issues: [
        JiraIssueKey("KEL-12")!: .init(summary: "Fix the login timeout on slow networks", status: "In Progress", category: .inProgress, icon: nil),
    ])

    static let gitHub: [GitHubNumber: GitHubItem] = [
        GitHubNumber(owner: "acme", repository: "kelpie", number: 412): .init(
            kind: .pullRequest, title: "Add link chips", state: .merged, author: "alice", updated: nil, checks: .passed,
        ),
        GitHubNumber(owner: "acme", repository: "kelpie", number: 413): .init(
            kind: .pullRequest, title: "Fold long messages", state: .draft, author: "bob", updated: nil, checks: .running,
        ),
    ]

    /// One of each thing a conversation draws, for screenshots rather than timing.
    private static var gallery: [ConversationEntry] {
        let reply = """
        ## Status of KEL-12

        The fix is in https://github.com/acme/kelpie/pull/412 and the issue is https://acme.atlassian.net/browse/KEL-12. \
        See https://github.com/acme/kelpie/blob/main/Sources/Reader.swift#L42, commit https://github.com/acme/kelpie/commit/8f3a2c1d9e and \
        https://acme.atlassian.net/wiki/spaces/ENG/pages/123/Release+Checklist, or https://example.com/docs/setup.

        - [x] Rename the reader
        - [ ] Run `make test` again

        > [!WARNING]
        > The migration drops the old cache.

        ```swift
        func refresh() async throws {
            let value = try await reader.read(line: 42) // keeps its place
            print("done", value)
        }
        ```

        ```diff
        -let old = 1
        +let new = 2
         unchanged
        ```

        | Issue | State | Pull request |
        |---|---|---|
        | KEL-12 | In Progress | https://github.com/acme/kelpie/pull/412 |
        | KEL-13 | Done | https://github.com/acme/kelpie/pull/413 |
        """
        let long = (1 ... 40).map { "line \($0) of a pasted log" }.joined(separator: "\n")
        return [
            entry("g0", .user("Can you check **KEL-12** and run `make test`?\nThe link is https://acme.atlassian.net/browse/KEL-12", nil)),
            entry("g1", .tools([
                ToolCall(name: "Bash", input: ["command": "make test"]), ToolCall(name: "Read", input: ["file_path": "/a/Reader.swift"]),
                ToolCall(name: "Edit", input: ["file_path": "/a/Reader.swift"]), ToolCall(name: "mcp__claude_ai_Atlassian__getJiraIssue", input: [:]),
            ])),
            entry("g2", .reply(reply, nil), blocks: MarkdownBlocks.parse(reply)),
            entry("g3", .user("Short one.", nil)),
            entry("g4", .reply("Done.", nil), blocks: MarkdownBlocks.parse("Done.")),
            entry("g5", .user("Here is the log:\n```\n\(long)\n```", nil)),
        ]
    }

    private static func sentence(_ seed: Int, words count: Int) -> String {
        (0 ..< count).map { words[($0 * 7 + seed * 13) % words.count] }.joined(separator: " ") + "."
    }

    private static func paragraph(_ seed: Int, sentences: Int) -> String {
        (0 ..< sentences).map { index in
            let text = sentence(seed + index, words: 14 + (seed + index) % 9)
            guard index % 3 == 1 else { return text }
            return "**\(text.prefix(18))**\(text.dropFirst(18)) See `ReplyView.swift` and https://github.com/acme/kelpie/pull/\(400 + seed % 50)."
        }.joined(separator: " ")
    }

    private static func longText(_ turn: Int) -> [ConversationEntry] {
        let reply = (0 ..< 6 + turn % 7).map { paragraph(turn * 31 + $0, sentences: 4 + $0 % 4) }.joined(separator: "\n\n")
        return [entry("u\(turn)", .user(sentence(turn, words: 12), nil)), entry("r\(turn)", .reply(reply, nil), blocks: MarkdownBlocks.parse(reply))]
    }

    private static func complex(_ turn: Int) -> [ConversationEntry] {
        let reply = complexReply(turn)
        var entries = [
            entry("u\(turn)", .user(message(turn), nil)),
            entry("t\(turn)", .tools((0 ..< 2 + turn % 5).map { ToolCall(name: "Bash", input: ["command": "gh pr view \(400 + $0)"]) })),
            entry("r\(turn)", .reply(reply, nil), blocks: MarkdownBlocks.parse(reply)),
        ]
        if turn % 4 == 0 {
            var run = SubagentRun(id: "s\(turn)", description: sentence(turn, words: 6), kind: "Explore", started: Date(timeIntervalSince1970: 0))
            run.step = "Read · WorkerFile.swift"
            entries.append(entry("s\(turn)", .subagent(run)))
        }
        if turn % 6 == 0 {
            let output = (0 ..< 12).map { " M Sources/File\($0).swift" }.joined(separator: "\n")
            entries.append(entry("x\(turn)", .shell("git status --short", output: output, nil)))
        }
        return entries
    }

    private static func message(_ turn: Int) -> String {
        guard turn % 3 == 0 else { return sentence(turn, words: 10 + turn % 30) }
        return "Can you check **KEL-\(100 + turn)** and run `make test` on https://acme.atlassian.net/browse/KEL-\(100 + turn)?\n"
            + sentence(turn, words: 14)
    }

    private static func complexReply(_ turn: Int) -> String {
        var parts = ["## Status of KEL-\(100 + turn)", paragraph(turn, sentences: 3)]
        parts.append((0 ..< 8).map { item in
            "- **Item \(item)** \(sentence(turn + item, words: 12))\(item % 3 == 0 ? "\n  - nested \(sentence(turn, words: 8))" : "")"
        }.joined(separator: "\n"))
        if turn % 2 == 0 {
            let link = "https://github.com/acme/kelpie/pull"
            let rows = (0 ..< 8 + turn % 8).map { row in
                "| KEL-\(100 + row) | `feature/branch-\(row)` | \(sentence(turn + row, words: 5)) | \(link)/\(400 + row) | \(row * 7)% |"
            }
            parts.append((["| Issue | Branch | Summary | Pull request | Coverage |", "|---|---|---|---|---|"] + rows).joined(separator: "\n"))
        }
        if turn % 3 != 1 {
            let code = (0 ..< 20 + turn % 25).map { line in
                "    let value\(line) = try await reader.read(line: \(line), of: transcript, window: .sliding) // \(sentence(line, words: 6))"
            }
            parts.append((["```swift", "func refresh() async throws {"] + code + ["}", "```"]).joined(separator: "\n"))
        }
        parts.append("> " + sentence(turn, words: 20))
        parts.append((0 ..< 4).map { "\($0 + 1). \(sentence(turn + $0, words: 16))" }.joined(separator: "\n"))
        parts.append("---")
        parts.append(paragraph(turn + 5, sentences: 5))
        return parts.joined(separator: "\n\n")
    }

    private static func entry(_ id: String, _ item: ConversationItem, blocks: [MarkdownBlock] = []) -> ConversationEntry {
        ConversationEntry(id: id, item: item, blocks: blocks)
    }
}
