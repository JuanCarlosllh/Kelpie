import Darwin
import Foundation
import KelpieCore
import KelpiePTY
import KelpieSession

public struct SessionHostOptions: Sendable {
    public var folder: String
    public var id: SessionID
    public var cols: UInt16
    public var rows: UInt16
    public var command: String?
    public var shell: String
    public var scrollbackBytes: Int

    public init(folder: String, id: SessionID, cols: UInt16, rows: UInt16, command: String?, shell: String, scrollbackBytes: Int = 50 << 20) {
        self.folder = folder
        self.id = id
        self.cols = cols
        self.rows = rows
        self.command = command
        self.shell = shell
        self.scrollbackBytes = scrollbackBytes
    }
}

package enum SessionHostError: Error, Equatable {
    case insecureFolder(String)
    case notASocket(String)
    case alreadyRunning
    case socket(SessionSocketError)
    case spawn(errno: Int32)
    case record(String)
    case system(operation: String, errno: Int32)
}

/// One process per terminal. It owns the device and the program, mirrors the output into a headless screen, and serves relays.
public enum SessionHost {
    public static let clientBufferLimit = 8 << 20
    public static let inputLimit = 1 << 20
    public static let killDelay: Duration = .seconds(2)
    public static let flushDeadline: Duration = .seconds(2)

    public static func run(_ options: SessionHostOptions, environment: [String: String] = ProcessInfo.processInfo.environment) -> Int32 {
        setsid()
        signal(SIGPIPE, SIG_IGN)
        do {
            let loop = try HostLoop(options: options, environment: environment)
            loop.run()
            return 0
        } catch {
            Log.sessions.error("session host did not start: \(String(describing: error), privacy: .public)")
            return 1
        }
    }

    static func program(for command: String?, shell: String) -> (path: String, arguments: [String]) {
        guard let command else {
            let name = shell.split(separator: "/").last.map(String.init) ?? "sh"
            return (shell, ["-" + name])
        }
        return ("/bin/bash", ["bash", "--noprofile", "--norc", "-c", command])
    }

    static func exitCode(of status: Int32) -> Int32 {
        let signaled = status & 0x7F
        return signaled == 0 ? (status >> 8) & 0xFF : 128 + signaled
    }
}

final class HostLoop {
    static let killTimer: UInt = 1
    static let flushTimer: UInt = 2
    static let reapTimer: UInt = 3
    static let submitTimer: UInt = 4
    static let panelTimer: UInt = 5
    static let foregroundTimer: UInt = 6

    let options: SessionHostOptions
    let queue: KQueue
    let socketPath: String
    let recordPath: String
    let listener: Int32
    let device: Int32
    let child: pid_t
    let terminalDevice: UInt32?
    let screen: VTScreen
    var clients: [Int32: Client] = [:]
    var relay: Int32?
    var agent: AgentStatus?
    var foreground: String?
    var foregroundGroup: pid_t = 0
    var foregroundAsked: UInt64 = 0
    var foregroundTimerRuns = false
    var pendingInput: [UInt8] = []
    var watchesDeviceWrite = false
    var pendingSubmit: [UInt8]?
    /// A message held back while the agent panel switches back to the main agent.
    var pendingMessage: String?
    var panelKeys = 0
    var exitCode: Int32?
    var ending = false
    var exitWhenFlushed = false
    var done = false

    init(options: SessionHostOptions, environment: [String: String]) throws {
        self.options = options
        socketPath = SessionRecord.socketPath(in: options.folder, id: options.id)
        recordPath = SessionRecord.recordPath(in: options.folder, id: options.id)
        queue = try KQueue()
        try Self.prepareFolder(options.folder)
        try Self.evictStaleSocket(at: socketPath)
        do {
            listener = try SessionSocket.listen(at: socketPath)
        } catch {
            throw SessionHostError.socket(error)
        }
        let program = SessionHost.program(for: options.command, shell: options.shell)
        do {
            let reporting = [AgentReporter.socketVariable: socketPath, AgentReporter.toolVariable: Bundle.main.executablePath ?? ""]
            (device, child) = try Self.spawn(program, environment: environment.merging(reporting) { $1 }, cols: options.cols, rows: options.rows)
        } catch {
            close(listener)
            unlink(socketPath)
            throw error
        }
        terminalDevice = Self.terminalDevice(of: device)
        screen = VTScreen(cols: options.cols, rows: options.rows, scrollbackBytes: options.scrollbackBytes)
        let record = SessionRecord(
            id: options.id,
            version: SessionFrame.version,
            hostPID: getpid(),
            childPID: child,
            started: Date(),
            folder: FileManager.default.currentDirectoryPath,
            command: options.command,
        )
        try Self.write(record, to: recordPath)
        SessionSocket.setNonBlocking(device)
        screen.onReply = { [weak self] bytes in
            guard let self, relay == nil else { return }
            queueInput(bytes)
        }
    }

    func run() {
        queue.watchSignal(SIGTERM)
        queue.watchSignal(SIGHUP)
        queue.watchSignal(SIGINT)
        queue.watchRead(listener)
        queue.watchRead(device)
        queue.watchExit(of: child)
        queue.startTimer(Self.reapTimer, milliseconds: 1000, repeats: true)
        var buffer = [UInt8](repeating: 0, count: 64 * 1024)
        reapIfExited(buffer: &buffer)
        while !done {
            do {
                try queue.wait { event in handle(event, buffer: &buffer) }
            } catch {
                Log.sessions.error("session host loop failed: \(String(describing: error), privacy: .public)")
                break
            }
        }
        cleanUp()
    }

    private func timerFired(_ ident: UInt, buffer: inout [UInt8]) {
        switch ident {
        case Self.killTimer: signalChildren(SIGKILL)
        case Self.submitTimer: submit()
        case Self.panelTimer: typeToMainAgent()
        case Self.foregroundTimer: checkForegroundAfterPause()
        case Self.reapTimer:
            reapIfExited(buffer: &buffer)
            checkForeground(rescan: true)
        default: done = true
        }
    }

    private func handle(_ event: kevent, buffer: inout [UInt8]) {
        switch Int32(event.filter) {
        case EVFILT_SIGNAL: beginEnd()
        case EVFILT_PROC where event.ident == UInt(child): childExited(buffer: &buffer)
        case EVFILT_PROC: agentExited(pid_t(event.ident))
        case EVFILT_TIMER: timerFired(event.ident, buffer: &buffer)
        case EVFILT_READ: readable(Int32(event.ident), available: event.data, buffer: &buffer)
        case EVFILT_WRITE: writable(Int32(event.ident))
        default: break
        }
    }

    private func readable(_ descriptor: Int32, available: Int, buffer: inout [UInt8]) {
        switch descriptor {
        case listener: acceptClients()
        case device:
            readDevice(buffer: &buffer, available: available)
            checkForegroundAfterRead()
        default: if let client = clients[descriptor] { readClient(client, buffer: &buffer) }
        }
    }

    private func writable(_ descriptor: Int32) {
        if descriptor == device {
            flushInput()
        } else if let client = clients[descriptor] {
            flush(client)
        }
    }

    /// The device is always read, so the program never blocks on a slow or absent client. `available` is what the event
    /// counted, so the loop stops there and saves the read that would only find the device empty.
    private func readDevice(buffer: inout [UInt8], available: Int = .max) {
        var left = available
        for _ in 0 ..< 16 {
            let count = buffer.withUnsafeMutableBytes { read(device, $0.baseAddress, $0.count) }
            if count < 0, errno == EINTR { continue }
            if count < 0, errno == EAGAIN { return }
            if count <= 0 { return deviceClosed(buffer: &buffer) }
            buffer.withUnsafeBytes { screen.write(UnsafeRawBufferPointer(rebasing: $0[..<count])) }
            if let relay, let client = clients[relay] {
                enqueue([SessionFrame.output(Array(buffer[..<count])).encoded], to: client)
            }
            left -= count
            if left <= 0 { return }
        }
    }

    /// Nobody holds the other side any more, so the device stays at EOF and must leave the queue or it would spin.
    private func deviceClosed(buffer: inout [UInt8]) {
        queue.unwatchRead(device)
        reapIfExited(buffer: &buffer)
    }

    /// The exit note is lost when the watch lands while the child is already exiting, so the host also polls.
    private func reapIfExited(buffer: inout [UInt8]) {
        var status: Int32 = 0
        if exitCode == nil, waitpid(child, &status, WNOHANG) == child { childExited(status: status, buffer: &buffer) }
    }

    private func childExited(status reaped: Int32? = nil, buffer: inout [UInt8]) {
        guard exitCode == nil else { return }
        var status: Int32 = 0
        if let reaped {
            status = reaped
        } else {
            while waitpid(child, &status, 0) < 0, errno == EINTR {}
        }
        exitCode = SessionHost.exitCode(of: status)
        checkForeground()
        queue.cancelTimer(Self.killTimer)
        queue.cancelTimer(Self.reapTimer)
        readDevice(buffer: &buffer)
        reportExit()
    }

    /// A host that is ended reports no exit, so its tab stays for the next launch, as after a crash.
    func reportExit() {
        guard let exitCode else { return }
        guard !ending, let relay, let client = clients[relay] else {
            if ending { done = true }
            return
        }
        enqueue([SessionFrame.exited(exitCode).encoded], to: client)
        client.closeWhenFlushed = true
        exitWhenFlushed = true
        queue.startTimer(Self.flushTimer, milliseconds: Int(SessionHost.flushDeadline.components.seconds * 1000))
        flush(client)
    }

    func resize(cols: UInt16, rows: UInt16) {
        guard cols > 0, rows > 0 else { return }
        var size = winsize(ws_row: rows, ws_col: cols, ws_xpixel: 0, ws_ypixel: 0)
        _ = ioctl(device, TIOCSWINSZ, &size)
        screen.resize(cols: cols, rows: rows)
    }

    func snapshotFrames() -> [[UInt8]] {
        let snapshot = screen.snapshot()
        var frames: [[UInt8]] = []
        var start = 0
        repeat {
            let end = min(start + SessionFrame.maxPayload, snapshot.count)
            frames.append(SessionFrame.output(Array(snapshot[start ..< end])).encoded)
            start = end
        } while start < snapshot.count
        return frames
    }

    func queueInput(_ bytes: [UInt8]) {
        guard pendingInput.count + bytes.count <= SessionHost.inputLimit else { return }
        pendingInput += bytes
        flushInput()
    }

    private func flushInput() {
        guard !pendingInput.isEmpty else { return }
        let written = (try? SessionSocket.write(device, pendingInput)) ?? pendingInput.count
        pendingInput.removeFirst(min(written, pendingInput.count))
        guard watchesDeviceWrite == pendingInput.isEmpty else { return }
        watchesDeviceWrite = !pendingInput.isEmpty
        queue.watchWrite(device, enabled: watchesDeviceWrite)
    }

    func beginEnd() {
        guard !ending else { return }
        ending = true
        if exitCode != nil {
            done = true
            return
        }
        signalChildren(SIGHUP)
        queue.startTimer(Self.killTimer, milliseconds: Int(SessionHost.killDelay.components.seconds * 1000))
    }

    private func signalChildren(_ number: Int32) {
        let foreground = tcgetpgrp(device)
        if foreground > 0 { killpg(foreground, number) }
        if foreground != child { killpg(child, number) }
    }

    private func cleanUp() {
        for client in clients.values {
            close(client.fd)
        }
        close(listener)
        close(device)
        var info = stat()
        if lstat(socketPath, &info) == 0, info.st_mode & S_IFMT == S_IFSOCK {
            unlink(socketPath)
        }
        unlink(recordPath)
    }
}
