import Darwin
import Foundation
import KelpieCore
import KelpieSession

enum SessionExecutable {
    /// The built kelpie-session next to the test bundle, which SwiftPM places in the products folder.
    /// `KELPIE_SESSION_EXECUTABLE` names another build, so a benchmark can time the optimised one.
    static let path: String = {
        if let other = ProcessInfo.processInfo.environment["KELPIE_SESSION_EXECUTABLE"] { return other }
        let products = Bundle.allBundles.first { $0.bundlePath.hasSuffix(".xctest") }?.bundleURL.deletingLastPathComponent()
            ?? URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent(".build/debug")
        return products.appendingPathComponent("kelpie-session").path
    }()
}

struct SessionFolder {
    let root: String
    let sessions: String

    /// Under /tmp, because a socket path is limited to 103 bytes and Foundation's temporary folders are longer than that.
    init() {
        var template = Array("/tmp/kelpie-XXXXXX".utf8CString)
        root = template.withUnsafeMutableBufferPointer { String(cString: mkdtemp($0.baseAddress!)) }
        sessions = root + "/sessions"
    }

    func remove() {
        try? FileManager.default.removeItem(atPath: root)
    }
}

final class HostFixture {
    let folder: SessionFolder
    let id: SessionID
    let pid: pid_t
    private var exited = false

    var socketPath: String { SessionRecord.socketPath(in: folder.sessions, id: id) }
    var recordPath: String { SessionRecord.recordPath(in: folder.sessions, id: id) }

    private init(folder: SessionFolder, id: SessionID, pid: pid_t) {
        self.folder = folder
        self.id = id
        self.pid = pid
    }

    enum FixtureError: Error {
        case spawn(errno: Int32)
        case hostDidNotStart
    }

    /// Starts the host as the relay does: a new session, standard descriptors on /dev/null, nothing else inherited.
    static func start(
        command: String?,
        cols: UInt16 = 80,
        rows: UInt16 = 24,
        environment: [String: String] = [:],
        folder: SessionFolder = SessionFolder(),
        id: SessionID = .random(),
    ) throws -> HostFixture {
        let arguments = [SessionExecutable.path, "host", folder.sessions, id.rawValue, String(cols), String(rows)] + (command.map { [$0] } ?? [])
        let variables = ["PATH": "/usr/bin:/bin:/usr/sbin:/sbin", "TERM": "xterm-256color", "HOME": folder.root, "SHELL": "/bin/sh"]
            .merging(environment) { $1 }.map { "\($0.key)=\($0.value)" }
        let pid = try spawnDetached(arguments, environment: variables, cwd: folder.root)
        let fixture = HostFixture(folder: folder, id: id, pid: pid)
        guard fixture.wait(for: { FileManager.default.fileExists(atPath: fixture.socketPath) && fixture.record != nil }, timeout: .seconds(5)) else {
            fixture.end()
            throw FixtureError.hostDidNotStart
        }
        return fixture
    }

    var record: SessionRecord? {
        guard let data = FileManager.default.contents(atPath: recordPath) else { return nil }
        return try? JSONDecoder().decode(SessionRecord.self, from: data)
    }

    var isRunning: Bool {
        guard !exited else { return false }
        var status: Int32 = 0
        if waitpid(pid, &status, WNOHANG) == pid { exited = true }
        return !exited
    }

    func client() throws -> SessionClient {
        try SessionClient(path: socketPath)
    }

    func wait(for condition: () -> Bool, timeout: Duration) -> Bool {
        let deadline = ContinuousClock.now + timeout
        while ContinuousClock.now < deadline {
            if condition() { return true }
            usleep(50000)
        }
        return condition()
    }

    func waitForExit(timeout: Duration) -> Bool {
        wait(for: { !isRunning }, timeout: timeout)
    }

    func end() {
        if let child = record?.childPID { killpg(child, SIGKILL) }
        if isRunning {
            kill(pid, SIGKILL)
            var status: Int32 = 0
            waitpid(pid, &status, 0)
            exited = true
        }
        folder.remove()
    }

    private static func spawnDetached(_ arguments: [String], environment: [String], cwd: String) throws -> pid_t {
        var attributes: posix_spawnattr_t?
        posix_spawnattr_init(&attributes)
        posix_spawnattr_setflags(&attributes, Int16(POSIX_SPAWN_SETSID | POSIX_SPAWN_CLOEXEC_DEFAULT))
        var actions: posix_spawn_file_actions_t?
        posix_spawn_file_actions_init(&actions)
        posix_spawn_file_actions_addchdir_np(&actions, cwd)
        for descriptor in 0 ..< 3 {
            posix_spawn_file_actions_addopen(&actions, Int32(descriptor), "/dev/null", descriptor == 0 ? O_RDONLY : O_WRONLY, 0)
        }
        defer {
            posix_spawnattr_destroy(&attributes)
            posix_spawn_file_actions_destroy(&actions)
        }
        let argv = arguments.map { strdup($0) } + [nil]
        let envp = environment.map { strdup($0) } + [nil]
        defer { (argv + envp).forEach { free($0) } }
        var pid: pid_t = 0
        let result = argv.withUnsafeBufferPointer { argv in
            envp.withUnsafeBufferPointer { envp in
                posix_spawn(&pid, arguments[0], &actions, &attributes, argv.baseAddress, envp.baseAddress)
            }
        }
        guard result == 0 else { throw FixtureError.spawn(errno: result) }
        return pid
    }
}

final class SessionClient {
    let fd: Int32
    private var decoder = SessionFrameDecoder()
    private var received: [SessionFrame] = []
    private var output = Data()

    init(path: String) throws {
        fd = try SessionSocket.connect(path)
    }

    func send(_ frame: SessionFrame) {
        _ = try? SessionSocket.write(fd, frame.encoded)
    }

    func hello(cols: UInt16 = 80, rows: UInt16 = 24, role: SessionFrame.Role = .relay, version: UInt16 = SessionFrame.version) {
        send(.hello(version: version, role: role, cols: cols, rows: rows))
    }

    /// Every frame so far, read until the predicate holds or the time is up.
    @discardableResult
    func frames(timeout: Duration = .seconds(5), until done: ([SessionFrame]) -> Bool) -> [SessionFrame] {
        let deadline = ContinuousClock.now + timeout
        var chunk = [UInt8](repeating: 0, count: 64 * 1024)
        while !done(received), ContinuousClock.now < deadline {
            var descriptor = pollfd(fd: fd, events: Int16(POLLIN), revents: 0)
            let remaining = max(1, Int32((deadline - ContinuousClock.now).components.seconds * 1000) + 1)
            guard poll(&descriptor, 1, remaining) > 0 else { continue }
            let count = chunk.withUnsafeMutableBytes { read(fd, $0.baseAddress, $0.count) }
            guard count > 0, let frames = try? decoder.feed(chunk[..<count]) else { break }
            received += frames
            for case let .output(bytes) in frames {
                output.append(contentsOf: bytes)
            }
        }
        return received
    }

    /// The output text so far, read until the marker shows up. The search only rescans the bytes that are new.
    func output(timeout: Duration = .seconds(5), until marker: String) -> String {
        let needle = Data(marker.utf8)
        var searched = 0
        frames(timeout: timeout) { _ in
            let start = max(0, searched - needle.count)
            searched = output.count
            return output.range(of: needle, in: start ..< output.count) != nil
        }
        return String(data: output, encoding: .utf8) ?? ""
    }

    /// True when the host closed the connection within the timeout.
    func waitForClose(timeout: Duration = .seconds(5)) -> Bool {
        let deadline = ContinuousClock.now + timeout
        var chunk = [UInt8](repeating: 0, count: 4096)
        while ContinuousClock.now < deadline {
            var descriptor = pollfd(fd: fd, events: Int16(POLLIN), revents: 0)
            guard poll(&descriptor, 1, 100) > 0 else { continue }
            let count = chunk.withUnsafeMutableBytes { read(fd, $0.baseAddress, $0.count) }
            if count <= 0 { return true }
        }
        return false
    }

    func close() {
        Darwin.close(fd)
    }

    static func text(of frames: [SessionFrame]) -> String {
        let bytes = frames.flatMap { frame -> [UInt8] in
            if case let .output(bytes) = frame { bytes } else { [] }
        }
        return String(bytes: bytes, encoding: .utf8) ?? ""
    }

    static func exitCode(in frames: [SessionFrame]) -> Int32? {
        for frame in frames {
            if case let .exited(code) = frame { return code }
        }
        return nil
    }
}
