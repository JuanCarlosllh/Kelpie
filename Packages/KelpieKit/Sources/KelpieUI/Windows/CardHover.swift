import KelpieCore

/// When the pull request card shows. A hover card waits before it opens and lingers so the pointer can reach it.
/// A pinned card, opened from the keyboard, ignores the pointer leaving.
struct CardHover {
    static let openDelay: Duration = .milliseconds(250)
    static let closeDelay: Duration = .milliseconds(150)

    private(set) var shown: Space?
    private(set) var isPinned = false
    private var wanted: Space?
    private var due: ContinuousClock.Instant?

    mutating func enter(glyph space: Space, at now: ContinuousClock.Instant) {
        wanted = space
        due = shown == nil ? now + Self.openDelay : now
    }

    mutating func enterCard() {
        guard shown != nil, !isPinned else { return }
        wanted = shown
        due = nil
    }

    mutating func leave(at now: ContinuousClock.Instant) {
        guard !isPinned else { return }
        wanted = nil
        due = now + Self.closeDelay
    }

    mutating func toggle(_ space: Space) {
        shown = shown == space ? nil : space
        isPinned = shown != nil
        wanted = shown
        due = nil
    }

    mutating func dismiss() {
        self = CardHover()
    }

    /// Applies a change that is due. Returns when to call again, or nil when nothing waits.
    mutating func settle(at now: ContinuousClock.Instant) -> ContinuousClock.Instant? {
        guard let due else { return nil }
        guard now >= due else { return due }
        shown = wanted
        isPinned = false
        self.due = nil
        return nil
    }
}
