import Foundation

/// The events for the orchestrator, kept in order until a wait takes them. They live as long as the app process.
@MainActor
public final class WorkerEvents {
    private struct Waiter {
        let id: UUID
        let continuation: CheckedContinuation<[WorkerEvent], Never>
    }

    /// How long a wait that answered counts as listening, while its exit wakes the orchestrator.
    public static let answerGrace: Duration = .seconds(5)

    private var pending: [WorkerEvent] = []
    private var waiters: [Waiter] = []
    private var answered: ContinuousClock.Instant?

    public init() {}

    public var queued: Int {
        pending.count
    }

    public func isListening(at now: ContinuousClock.Instant) -> Bool {
        !waiters.isEmpty || answered.map { $0.duration(to: now) < Self.answerGrace } == true
    }

    public func raise(_ event: WorkerEvent) {
        pending.append(event)
        deliver()
    }

    /// For a wait whose caller left before its reply was written, so the next wait still gets them first.
    public func putBack(_ events: [WorkerEvent]) {
        pending.insert(contentsOf: events, at: 0)
        deliver()
    }

    /// Every queued event at once, else the next one. A cancelled wait takes nothing and answers an empty list.
    public func next() async -> [WorkerEvent] {
        if !pending.isEmpty {
            answered = .now
            defer { pending = [] }
            return pending
        }
        let id = UUID()
        return await withTaskCancellationHandler {
            await withCheckedContinuation { continuation in
                guard !Task.isCancelled else { return continuation.resume(returning: []) }
                waiters.append(Waiter(id: id, continuation: continuation))
            }
        } onCancel: {
            Task { @MainActor in self.cancel(id) }
        }
    }

    private func deliver() {
        guard !pending.isEmpty, !waiters.isEmpty else { return }
        let waiter = waiters.removeFirst()
        answered = .now
        defer { pending = [] }
        waiter.continuation.resume(returning: pending)
    }

    private func cancel(_ id: UUID) {
        guard let index = waiters.firstIndex(where: { $0.id == id }) else { return }
        waiters.remove(at: index).continuation.resume(returning: [])
    }
}
