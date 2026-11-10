import Darwin
import Foundation
import KelpieCore

@MainActor
public final class SessionHosts: SessionHosting {
    public static let environmentKey = "KELPIE_SESSIONS"

    public let folder: String
    private let executable: String
    private let lock: Int32
    private var channels: [SessionID: SessionChannel] = [:]

    /// Falls back when a socket path in `folder` would exceed the Unix socket limit.
    public init(folder: String, fallback: String, executable: String) throws(SessionHostsError) {
        let sample = SessionRecord.socketPath(in: folder, id: SessionID.random())
        self.folder = sample.utf8.count <= SessionSocket.maxPathBytes ? folder : fallback
        self.executable = executable
        try Self.prepare(self.folder)
        lock = try Self.acquireLock(in: self.folder)
    }

    deinit {
        close(lock)
    }

    public static func resolve(environment: [String: String], home: String, variant: String, executable: String) throws(SessionHostsError) -> SessionHosts {
        let folder = if let override = environment[environmentKey], !override.isEmpty {
            override
        } else {
            "\(home)/Library/Application Support/Kelpie/sessions-\(variant)"
        }
        return try SessionHosts(folder: folder, fallback: "/tmp/kelpie-\(getuid())/\(variant)", executable: executable)
    }

    public func relay(_ launch: TerminalLaunch, session: SessionID) -> TerminalLaunch {
        let words = [executable, "attach", folder, session.rawValue] + (launch.command.map { [$0] } ?? [])
        return TerminalLaunch(
            command: words.map(ShellWords.quoted).joined(separator: " "),
            workingDirectory: launch.workingDirectory,
            environment: launch.environment,
            orchestrator: launch.orchestrator,
        )
    }

    /// Records whose host answers. Sockets and records that nobody serves are removed.
    public func running() -> [SessionRecord] {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: folder)) ?? []
        let ids = Set(names.compactMap { name -> SessionID? in
            guard let dot = name.lastIndex(of: "."), ["json", "sock"].contains(name[name.index(after: dot)...]) else { return nil }
            return SessionID(rawValue: String(name[..<dot]))
        })
        return ids.sorted { $0.rawValue < $1.rawValue }.compactMap { id in
            let socket = SessionRecord.socketPath(in: folder, id: id)
            let record = SessionRecord.recordPath(in: folder, id: id)
            guard let fd = try? SessionSocket.connect(socket) else {
                unlink(socket)
                unlink(record)
                return nil
            }
            close(fd)
            guard let data = FileManager.default.contents(atPath: record), let decoded = try? JSONDecoder().decode(SessionRecord.self, from: data) else {
                return nil
            }
            return decoded
        }
    }

    public func end(_ id: SessionID) {
        let socket = SessionRecord.socketPath(in: folder, id: id)
        guard let fd = try? SessionSocket.connect(socket) else {
            unlink(socket)
            unlink(SessionRecord.recordPath(in: folder, id: id))
            return
        }
        _ = try? SessionSocket.write(fd, SessionFrame.hello(version: SessionFrame.version, role: .control, cols: 0, rows: 0).encoded + SessionFrame.end.encoded)
        close(fd)
    }

    public func watch(_ session: SessionID, update: @escaping @MainActor @Sendable (SessionUpdate) -> Void) {
        channels[session]?.cancel()
        let channel = SessionChannel(path: SessionRecord.socketPath(in: folder, id: session)) { next in
            DispatchQueue.main.async { MainActor.assumeIsolated { update(next) } }
        }
        channels[session] = channel
        channel.start()
    }

    public func answer(_ session: SessionID, _ answer: AgentAnswer) {
        channels[session]?.send(.answer(answer))
    }

    public func steer(_ session: SessionID, _ steer: AgentSteer) {
        channels[session]?.send(.steer(steer))
    }

    public func unwatch(_ session: SessionID) {
        channels.removeValue(forKey: session)?.cancel()
    }

    private static func prepare(_ folder: String) throws(SessionHostsError) {
        var info = stat()
        guard lstat(folder, &info) == 0 else {
            let error = errno
            guard error == ENOENT else { throw .system(operation: "stat \(folder)", errno: error) }
            let parent = (folder as NSString).deletingLastPathComponent
            if lstat(parent, &info) != 0 { mkdir(parent, 0o700) }
            guard mkdir(folder, 0o700) == 0 else { throw .system(operation: "mkdir \(folder)", errno: errno) }
            return
        }
        let isPrivate = info.st_mode & S_IFMT == S_IFDIR && info.st_uid == getuid() && info.st_mode & 0o077 == 0
        guard isPrivate else { throw .insecureFolder(folder) }
    }

    private static func acquireLock(in folder: String) throws(SessionHostsError) -> Int32 {
        let path = folder + "/.lock"
        let fd = open(path, O_RDWR | O_CREAT | O_CLOEXEC, 0o600)
        guard fd >= 0 else { throw .system(operation: "open \(path)", errno: errno) }
        guard flock(fd, LOCK_EX | LOCK_NB) == 0 else {
            let error = errno
            close(fd)
            if error == EWOULDBLOCK { throw .locked(folder: folder) }
            throw .system(operation: "flock \(path)", errno: error)
        }
        return fd
    }
}
