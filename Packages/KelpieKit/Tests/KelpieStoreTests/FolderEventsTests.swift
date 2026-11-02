import Foundation
import KelpieCore
import KelpieStore
import Testing

struct FolderEventsTests {
    private let folder: String

    init() throws {
        let temporary = try FileManager.default.url(
            for: .itemReplacementDirectory,
            in: .userDomainMask,
            appropriateFor: URL(fileURLWithPath: NSTemporaryDirectory()),
            create: true,
        )
        folder = try #require(Folder.realPath(temporary.path))
    }

    @Test func aWriteReachesTheWatcherWithinTwoSeconds() async throws {
        let (events, sink) = AsyncStream.makeStream(of: [String]?.self)
        let watch = FolderEvents().watch([folder]) { sink.yield($0) }
        defer { watch.stop() }
        let path = "\(folder)/new.txt"
        try Data("x".utf8).write(to: URL(fileURLWithPath: path))

        let seen = await Self.first(in: events, within: .seconds(2)) { $0?.contains(path) ?? true }

        #expect(seen)
    }

    @Test func aStoppedWatchReportsNothing() async throws {
        let (events, sink) = AsyncStream.makeStream(of: [String]?.self)
        let watch = FolderEvents().watch([folder]) { sink.yield($0) }
        watch.stop()
        try Data("x".utf8).write(to: URL(fileURLWithPath: "\(folder)/late.txt"))

        let seen = await Self.first(in: events, within: .seconds(1)) { _ in true }

        #expect(!seen)
    }

    private static func first(
        in events: AsyncStream<[String]?>,
        within limit: Duration,
        where matches: @escaping @Sendable ([String]?) -> Bool,
    ) async -> Bool {
        await withTaskGroup(of: Bool.self) { group in
            group.addTask {
                for await event in events where matches(event) {
                    return true
                }
                return false
            }
            group.addTask {
                try? await Task.sleep(for: limit)
                return false
            }
            let first = await group.next() ?? false
            group.cancelAll()
            return first
        }
    }
}
