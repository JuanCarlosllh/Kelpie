import AppKit
import KelpieCore
import Observation

/// Checks for a newer release, stages it, and restarts into it once `RestartRule` allows or the user asks.
@MainActor
@Observable
final class UpdateTasks {
    struct Presence {
        var isActive: Bool
        var inputIdle: TimeInterval
    }

    static let firstCheck: Duration = .seconds(30)
    static let pollInterval: Duration = .seconds(30)

    private(set) var staged: StagedUpdate?
    private(set) var current: SemanticVersion?
    /// Why this copy never updates itself, until `start` runs.
    @ObservationIgnored var unavailable = UpdateError.unavailable("this build does not update itself")
    @ObservationIgnored var onChange: () -> Void = {}
    @ObservationIgnored var quit: () -> Void = { DispatchQueue.main.async { NSApp.terminate(nil) } }
    @ObservationIgnored var presence: () -> Presence = {
        Presence(
            isActive: NSApp.isActive,
            inputIdle: CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: CGEventType(rawValue: ~0) ?? .null),
        )
    }

    @ObservationIgnored private var refresh = UpdateRefresh()
    @ObservationIgnored private var source: (any UpdateSource)?
    @ObservationIgnored private var installer: (any UpdateInstalling)?
    @ObservationIgnored private var isAutomatic: () -> Bool = { false }
    @ObservationIgnored private var hasUnsavedEdits: () -> Bool = { true }
    @ObservationIgnored private var isChecking = false
    @ObservationIgnored private var inactiveSince: Date?
    @ObservationIgnored private var poll: Task<Void, Never>?
    @ObservationIgnored private var observers: [NSObjectProtocol] = []

    func start(
        source: any UpdateSource, installer: any UpdateInstalling, current: SemanticVersion, isAutomatic: @escaping () -> Bool,
        hasUnsavedEdits: @escaping () -> Bool, polls: Bool = true,
    ) {
        self.source = source
        self.installer = installer
        self.current = current
        self.isAutomatic = isAutomatic
        self.hasUnsavedEdits = hasUnsavedEdits
        if !presence().isActive { inactiveSince = .now }
        watchActivation()
        guard polls else { return }
        poll?.cancel()
        poll = Task { [weak self] in
            guard await (try? Task.sleep(for: Self.firstCheck)) != nil else { return }
            repeat {
                guard let self else { return }
                await tick()
            } while await (try? Task.sleep(for: Self.pollInterval)) != nil
        }
    }

    func tick(now: ContinuousClock.Instant = .now, date: Date = .now) async {
        guard isAutomatic() else { return }
        if refresh.isDue(now: now) { _ = try? await check(now: now) }
        guard staged != nil, isIdle(at: date) else { return }
        do {
            try restart(inBackground: !presence().isActive)
        } catch {
            Log.update.error("automatic restart failed: \(error.description, privacy: .public)")
        }
    }

    /// The staged update after the check, or nil while Kelpie runs the newest release.
    @discardableResult
    func check(now: ContinuousClock.Instant = .now) async throws(UpdateError) -> StagedUpdate? {
        guard let source, let current else { throw unavailable }
        guard !isChecking else { return staged }
        isChecking = true
        defer { isChecking = false }
        do {
            if let update = try await source.latest(newerThan: staged?.version ?? current) {
                let next = try await source.stage(update)
                if let staged { Self.discard(staged) }
                staged = next
                Log.update.info("staged Kelpie \(next.version.description, privacy: .public)")
                onChange()
            }
            refresh.succeed(at: now)
            return staged
        } catch {
            if refresh.fail(error, at: now) { Log.update.error("update check failed: \(error.description, privacy: .public)") }
            throw error
        }
    }

    func isIdle(at date: Date = .now) -> Bool {
        let presence = presence()
        let inactiveFor = presence.isActive ? 0 : date.timeIntervalSince(inactiveSince ?? date)
        return RestartRule.allows(isActive: presence.isActive, inputIdle: presence.inputIdle, inactiveFor: inactiveFor, hasUnsavedEdits: hasUnsavedEdits())
    }

    /// A helper that cannot start would fail again on every tick, so the update is dropped until the next check.
    func restart(inBackground: Bool) throws(UpdateError) {
        guard let staged, let installer else { throw .cannotInstall("no update has been downloaded") }
        do {
            try installer.install(staged, inBackground: inBackground)
        } catch {
            Self.discard(staged)
            self.staged = nil
            refresh.fail(error, at: .now)
            onChange()
            throw error
        }
        Log.update.info("restarting into Kelpie \(staged.version.description, privacy: .public)")
        quit()
    }

    private func watchActivation() {
        guard observers.isEmpty else { return }
        let center = NotificationCenter.default
        observers = [
            center.addObserver(forName: NSApplication.didResignActiveNotification, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.inactiveSince = .now }
            },
            center.addObserver(forName: NSApplication.didBecomeActiveNotification, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.inactiveSince = nil }
            },
        ]
    }

    private static func discard(_ update: StagedUpdate) {
        try? FileManager.default.removeItem(at: update.app.deletingLastPathComponent())
    }
}
