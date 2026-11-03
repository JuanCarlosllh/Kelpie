public protocol FolderWatching: Sendable {
    /// Calls `changed` on a background queue with the changed paths, or with nil when events were lost and everything must be read again.
    func watch(_ folders: [String], changed: @escaping @Sendable ([String]?) -> Void) -> any FolderWatch
}

public protocol FolderWatch: AnyObject, Sendable {
    func stop()
}
