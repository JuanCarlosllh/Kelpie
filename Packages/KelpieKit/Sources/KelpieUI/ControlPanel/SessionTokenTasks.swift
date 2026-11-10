import KelpieCore

/// Reads the model and tokens of the shown agents every few seconds, and only while the Control Panel shows.
@MainActor
final class SessionTokenTasks {
    private static let tick: Duration = .seconds(10)

    private(set) var tokens: [String: SessionTokens] = [:]
    var onChange: (@MainActor () -> Void)?
    private var reader: (any SessionTokenReading)?
    private var sessions: (@MainActor () -> Set<String>?)?
    private var poll: Task<Void, Never>?
    private var isReading = false

    /// `sessions` gives nil while nobody sees the board, which skips the tick.
    func start(reader: any SessionTokenReading, sessions: @escaping @MainActor () -> Set<String>?) {
        self.reader = reader
        self.sessions = sessions
        poll?.cancel()
        poll = Task { [weak self] in
            while await (try? Task.sleep(for: Self.tick)) != nil {
                await self?.read()
            }
        }
    }

    func readSoon() {
        Task { await read() }
    }

    private func read() async {
        guard let reader, !isReading, let ids = sessions?(), !ids.isEmpty else { return }
        isReading = true
        defer { isReading = false }
        let found = await reader.tokens(of: ids)
        guard found != tokens else { return }
        tokens = found
        onChange?()
    }
}
