import Foundation
import KelpieCore

/// Reads a followed space at once, then whenever its files or its git folder change, and when an agent in it stops.
@MainActor
final class SourceControlTasks {
    private struct Follow {
        let folder: String
        var folders: RepositoryFolders?
        var watch: (any FolderWatch)?
        var throttle = RefreshThrottle()
        var timer: Task<Void, Never>?
    }

    private let reader: any ChangeReading
    private let watcher: any FolderWatching
    private var followed: [Space: Follow] = [:]
    private(set) var refresh = SourceControlRefresh()
    var onChange: (() -> Void)?
    /// After each good read of a space, for its open diffs.
    var onRead: ((Space) -> Void)?

    init(reader: any ChangeReading, watcher: any FolderWatching) {
        self.reader = reader
        self.watcher = watcher
    }

    /// Each space maps to its folder. A space left out stops being watched, and one added is read at once.
    func follow(_ spaces: [Space: String]) {
        for (space, follow) in followed where spaces[space] != follow.folder {
            follow.watch?.stop()
            follow.timer?.cancel()
            followed[space] = nil
        }
        for (space, folder) in spaces where followed[space] == nil {
            followed[space] = Follow(folder: folder)
            start(space, in: folder)
        }
    }

    /// An agent that stopped may have written files whose events the watcher merged away.
    func refresh(_ space: Space) {
        schedule(space)
    }

    /// The watch starts before the first read, so no write between the two is missed.
    private func start(_ space: Space, in folder: String) {
        let reader = reader
        Task {
            let folders = try? await reader.folders(of: folder)
            guard followed[space]?.folder == folder else { return }
            if let folders {
                followed[space]?.folders = folders
                let roots = folders.gitDir.hasPrefix(folders.root + "/") ? [folders.root] : [folders.root, folders.gitDir]
                followed[space]?.watch = watcher.watch(roots) { [weak self] paths in
                    Task { @MainActor in self?.received(paths, in: space) }
                }
            }
            run(space)
        }
    }

    /// Lost events read everything again. Working files count only when git does not ignore them.
    private func received(_ paths: [String]?, in space: Space) {
        guard let folders = followed[space]?.folders else { return }
        guard let paths else { return schedule(space) }
        let kinds = paths.map { WatchedPath.kind(of: $0, root: folders.root, gitDir: folders.gitDir) }
        if kinds.contains(.git) { return schedule(space) }
        let files = zip(paths, kinds).filter { $0.1 == .files }.map(\.0)
        guard !files.isEmpty else { return }
        let reader = reader
        Task {
            let ignored = await reader.ignored(files, in: folders.root)
            if files.contains(where: { !ignored.contains($0) }) { schedule(space) }
        }
    }

    private func schedule(_ space: Space) {
        guard let due = followed[space]?.throttle.event(at: .now) else { return }
        wait(until: due, for: space)
    }

    private func wait(until due: ContinuousClock.Instant, for space: Space) {
        followed[space]?.timer = Task { [weak self] in
            guard await (try? Task.sleep(until: due)) != nil else { return }
            self?.run(space)
        }
    }

    /// A task of its own, because a cancelled git read returns as a failure.
    private func run(_ space: Space) {
        guard let folder = followed[space]?.folder else { return }
        followed[space]?.throttle.fire()
        let reader = reader
        Task {
            let result: Result<SpaceChanges, ChangeError>
            do throws(ChangeError) {
                result = try await .success(reader.changes(in: folder))
            } catch {
                result = .failure(error)
            }
            finish(space, folder: folder, with: result)
        }
    }

    private func finish(_ space: Space, folder: String, with result: Result<SpaceChanges, ChangeError>) {
        guard followed[space]?.folder == folder else { return }
        switch result {
        case let .success(changes):
            refresh.apply(changes, to: space)
            onRead?(space)
        case let .failure(error):
            if refresh.fail(error, of: space) {
                Log.git.error("source control of \(space.argument, privacy: .private) could not be read: \(error.description, privacy: .public)")
            }
        }
        if let next = followed[space]?.throttle.finished(at: .now) { wait(until: next, for: space) }
        onChange?()
    }
}
