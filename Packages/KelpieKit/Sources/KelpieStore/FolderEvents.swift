import CoreServices
import Foundation
import KelpieCore

public final class FolderEvents: FolderWatching {
    public init() {}

    public func watch(_ folders: [String], changed: @escaping @Sendable ([String]?) -> Void) -> any FolderWatch {
        FolderEventStream(folders: folders, changed: changed)
    }
}

/// One FSEvents stream with file-level events. Its C callback is built here, outside any actor, because FSEvents calls it on its own queue.
private final class FolderEventStream: FolderWatch, @unchecked Sendable {
    private static let lost = FSEventStreamEventFlags(
        kFSEventStreamEventFlagMustScanSubDirs | kFSEventStreamEventFlagUserDropped | kFSEventStreamEventFlagKernelDropped,
    )

    private let changed: @Sendable ([String]?) -> Void
    private let queue = DispatchQueue(label: "kelpie.folder-events")
    private let lock = NSLock()
    private var stream: FSEventStreamRef?

    init(folders: [String], changed: @escaping @Sendable ([String]?) -> Void) {
        self.changed = changed
        var context = FSEventStreamContext(version: 0, info: Unmanaged.passUnretained(self).toOpaque(), retain: nil, release: nil, copyDescription: nil)
        let flags = kFSEventStreamCreateFlagFileEvents | kFSEventStreamCreateFlagNoDefer | kFSEventStreamCreateFlagUseCFTypes
        stream = FSEventStreamCreate(
            nil,
            { _, info, count, paths, flags, _ in
                guard let info else { return }
                let watcher = Unmanaged<FolderEventStream>.fromOpaque(info).takeUnretainedValue()
                let list = unsafeBitCast(paths, to: NSArray.self) as? [String] ?? []
                let isLost = (0 ..< count).contains { flags[$0] & FolderEventStream.lost != 0 }
                watcher.changed(isLost ? nil : list)
            },
            &context,
            folders as CFArray,
            FSEventStreamEventId(kFSEventStreamEventIdSinceNow),
            0.1,
            FSEventStreamCreateFlags(flags),
        )
        if let stream {
            FSEventStreamSetDispatchQueue(stream, queue)
            FSEventStreamStart(stream)
        }
    }

    deinit {
        stop()
    }

    func stop() {
        lock.lock()
        defer { lock.unlock() }
        guard let stream else { return }
        FSEventStreamStop(stream)
        FSEventStreamInvalidate(stream)
        FSEventStreamRelease(stream)
        self.stream = nil
    }
}
