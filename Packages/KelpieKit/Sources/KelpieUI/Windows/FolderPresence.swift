import KelpieCore

/// Which folders exist, asked of the disk once per `maxAge` at most, since a check can stall on a sleeping or network volume.
struct FolderPresence {
    static let maxAge: Duration = .seconds(2)

    var check: (String) -> Bool = Folder.exists
    private var known: [String: Bool] = [:]
    private var since: ContinuousClock.Instant?

    mutating func forget() {
        known = [:]
        since = nil
    }

    mutating func exists(_ path: String, at now: ContinuousClock.Instant = .now) -> Bool {
        if let since, now - since > Self.maxAge { forget() }
        if let found = known[path] { return found }
        since = since ?? now
        let found = check(path)
        known[path] = found
        return found
    }
}
