import KelpieCore
import KelpieGit
@testable import KelpieUI
import Testing

@MainActor
struct WorktreeTasksTests {
    private let project = ProjectID(rawValue: 1)

    // Catches: the second of several deletions in one project failing with busy instead of waiting its turn
    @Test func workThatWaitsForAFreeProjectRunsAfterTheBusyWork() async throws {
        let tasks = WorktreeTasks(worktrees: GitWorktrees { [:] })
        var order: [String] = []
        let (release, released) = AsyncStream.makeStream(of: Void.self)

        let first = Task {
            try await tasks.whileBusy(project) {
                order.append("first starts")
                for await _ in release {
                    break
                }
                order.append("first ends")
            }
        }
        while !tasks.busy.contains(project) {
            await Task.yield()
        }
        let second = Task {
            try await tasks.whenFree(project) { order.append("second") }
        }
        await Task.yield()
        #expect(order == ["first starts"])

        released.yield()
        try await first.value
        try await second.value

        #expect(order == ["first starts", "first ends", "second"])
        #expect(tasks.busy.isEmpty)
    }
}
