import Darwin
import Foundation
import KelpieCore

public struct RelayOptions: Sendable {
    public var folder: String
    public var id: SessionID
    public var command: String?
    public var executable: String
    public var input: Int32
    public var output: Int32

    public init(folder: String, id: SessionID, command: String?, executable: String, input: Int32 = 0, output: Int32 = 1) {
        self.folder = folder
        self.id = id
        self.command = command
        self.executable = executable
        self.input = input
        self.output = output
    }
}

enum RelayError: Error {
    case hostExited(status: Int32)
    case hostTimedOut
    case spawn(errno: Int32)
    case socket(SessionSocketError)
}

/// The command Ghostty runs in a tab. It connects to the session host, or starts one, and forwards bytes both ways.
public enum Relay {
    public static let startTimeout: Duration = .seconds(3)
    public static let reconnectWindow: Duration = .seconds(2)
    static let endedMessage = "\r\nsession ended\r\n"

    public static func run(_ options: RelayOptions) -> Int32 {
        guard let queue = try? KQueue() else { return 1 }
        return RelayLoop(options: options, queue: queue).run()
    }

    /// Ghostty reports a finished command only after a start marker, so every attach opens one.
    static let startReport = "\u{1B}]133;C\u{07}"

    static func exitReport(_ code: Int32) -> String {
        "\u{1B}]133;D;\(code)\u{07}"
    }

    static func hostArguments(folder: String, id: SessionID, size: (cols: UInt16, rows: UInt16), command: String?) -> [String] {
        ["host", folder, id.rawValue, String(size.cols), String(size.rows)] + (command.map { [$0] } ?? [])
    }
}

private final class RelayLoop {
    private let options: RelayOptions
    private let queue: KQueue
    private let path: String
    private var socket: Int32 = -1
    private var decoder = SessionFrameDecoder()
    private var saved: termios?

    init(options: RelayOptions, queue: KQueue) {
        self.options = options
        self.queue = queue
        path = SessionRecord.socketPath(in: options.folder, id: options.id)
    }

    func run() -> Int32 {
        do {
            try connectOrCreate()
        } catch {
            report("could not start the session: \(error)")
            return 1
        }
        enterRawMode()
        defer { restoreTerminal() }
        queue.watchSignal(SIGWINCH)
        queue.watchRead(options.input)
        attach()
        var buffer = [UInt8](repeating: 0, count: 64 * 1024)
        while true {
            var result: Int32?
            do {
                try queue.wait { event in
                    guard result == nil else { return }
                    result = handle(event, buffer: &buffer)
                }
            } catch {
                return 1
            }
            if let result { return result }
        }
    }

    private func handle(_ event: kevent, buffer: inout [UInt8]) -> Int32? {
        if event.filter == Int16(EVFILT_SIGNAL) {
            send(.resize(cols: size.cols, rows: size.rows))
            return nil
        }
        if event.ident == UInt(options.input) {
            let count = buffer.withUnsafeMutableBytes { read(options.input, $0.baseAddress, $0.count) }
            guard count > 0 else { return 0 }
            send(.input(Array(buffer[..<count])))
            return nil
        }
        guard event.ident == UInt(socket) else { return nil }
        let count = buffer.withUnsafeMutableBytes { read(socket, $0.baseAddress, $0.count) }
        guard count > 0 else { return lost() }
        do {
            for frame in try decoder.feed(buffer[..<count]) {
                if let result = handle(frame) { return result }
            }
        } catch {
            report("protocol error: \(error)")
            return 1
        }
        return nil
    }

    private func handle(_ frame: SessionFrame) -> Int32? {
        switch frame {
        case let .output(bytes):
            write(bytes)
            return nil
        case let .exited(code):
            write(Array(Relay.exitReport(code).utf8))
            return code
        case .end:
            write(Array(Relay.endedMessage.utf8))
            return 0
        case .hello, .input, .resize, .report, .agent, .foreground, .answer, .steer:
            return nil
        }
    }

    /// A dropped connection is retried, but never turned into a new host: that is the app's decision.
    /// No exit code is reported, so the app keeps the tab and gives it a fresh shell on the next launch.
    private func lost() -> Int32? {
        close(socket)
        socket = -1
        let deadline = ContinuousClock.now + Relay.reconnectWindow
        while ContinuousClock.now < deadline {
            if let fd = try? SessionSocket.connect(path) {
                socket = fd
                attach()
                return nil
            }
            usleep(100_000)
        }
        write(Array(Relay.endedMessage.utf8))
        return 1
    }

    private func attach() {
        decoder = SessionFrameDecoder()
        queue.watchRead(socket)
        write(Array(Relay.startReport.utf8))
        send(.hello(version: SessionFrame.version, role: .relay, cols: size.cols, rows: size.rows))
    }

    private func send(_ frame: SessionFrame) {
        guard socket >= 0 else { return }
        _ = try? SessionSocket.write(socket, frame.encoded)
    }

    private func write(_ bytes: [UInt8]) {
        var offset = 0
        while offset < bytes.count {
            let count = bytes.withUnsafeBytes { Darwin.write(options.output, $0.baseAddress! + offset, $0.count - offset) }
            if count < 0 {
                if errno == EINTR { continue }
                return
            }
            offset += count
        }
    }

    private func report(_ message: String) {
        write(Array("\r\nkelpie-session: \(message)\r\n".utf8))
    }

    private var size: (cols: UInt16, rows: UInt16) {
        var size = winsize()
        guard ioctl(options.input, TIOCGWINSZ, &size) == 0, size.ws_col > 0, size.ws_row > 0 else { return (80, 24) }
        return (size.ws_col, size.ws_row)
    }

    private func connectOrCreate() throws(RelayError) {
        if let fd = try? SessionSocket.connect(path) {
            socket = fd
            return
        }
        let host = try spawnHost()
        let deadline = ContinuousClock.now + Relay.startTimeout
        while ContinuousClock.now < deadline {
            if let fd = try? SessionSocket.connect(path) {
                socket = fd
                return
            }
            var status: Int32 = 0
            if waitpid(host, &status, WNOHANG) == host { throw .hostExited(status: status) }
            usleep(50000)
        }
        throw .hostTimedOut
    }

    /// The host gets its own session and only the standard descriptors, all on /dev/null.
    private func spawnHost() throws(RelayError) -> pid_t {
        var attributes: posix_spawnattr_t?
        posix_spawnattr_init(&attributes)
        posix_spawnattr_setflags(&attributes, Int16(POSIX_SPAWN_SETSID | POSIX_SPAWN_CLOEXEC_DEFAULT))
        var actions: posix_spawn_file_actions_t?
        posix_spawn_file_actions_init(&actions)
        posix_spawn_file_actions_addopen(&actions, 0, "/dev/null", O_RDONLY, 0)
        posix_spawn_file_actions_addopen(&actions, 1, "/dev/null", O_WRONLY, 0)
        posix_spawn_file_actions_addopen(&actions, 2, "/dev/null", O_WRONLY, 0)
        defer {
            posix_spawnattr_destroy(&attributes)
            posix_spawn_file_actions_destroy(&actions)
        }
        let arguments = [options.executable] + Relay.hostArguments(folder: options.folder, id: options.id, size: size, command: options.command)
        let strings = arguments.map { strdup($0) }
        defer { strings.forEach { free($0) } }
        var pid: pid_t = 0
        let result = (strings + [nil]).withUnsafeBufferPointer { argv in
            posix_spawn(&pid, options.executable, &actions, &attributes, argv.baseAddress, environ)
        }
        guard result == 0 else { throw .spawn(errno: result) }
        return pid
    }

    private func enterRawMode() {
        var current = termios()
        guard tcgetattr(options.input, &current) == 0 else { return }
        saved = current
        cfmakeraw(&current)
        tcsetattr(options.input, TCSANOW, &current)
    }

    private func restoreTerminal() {
        guard var saved else { return }
        tcsetattr(options.input, TCSANOW, &saved)
    }
}
