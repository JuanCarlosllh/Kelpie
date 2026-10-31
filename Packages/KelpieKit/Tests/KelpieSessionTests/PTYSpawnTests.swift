import Darwin
import Foundation
import KelpiePTY
import Testing

struct PTYSpawnTests {
    @Test func theChildOwnsItsDeviceAsTheForegroundGroup() throws {
        let child = try PTYChild.spawn(script: "tty; ps -o tpgid= -p $$")
        defer { child.end() }

        let lines = child.readLines()

        #expect(lines.count == 2)
        #expect(lines.first == String(cString: ptsname(child.primary)))
        #expect(lines.last.flatMap { Int($0) } == Int(child.pid))
    }

    @Test func aResizeOnThePrimarySideChangesTheSizeTheChildSees() throws {
        let child = try PTYChild.spawn(script: "stty size; read line; stty size", cols: 80, rows: 24)
        defer { child.end() }
        #expect(child.read(until: "24 80"))

        var size = winsize(ws_row: 40, ws_col: 120, ws_xpixel: 0, ws_ypixel: 0)
        #expect(ioctl(child.primary, TIOCSWINSZ, &size) == 0)
        #expect(write(child.primary, "\n", 1) == 1)

        #expect(child.readLines().last == "40 120")
    }

    @Test func theChildStartsInTheRequestedFolder() throws {
        let child = try PTYChild.spawn(script: "pwd", cwd: "/private/tmp")
        defer { child.end() }

        #expect(child.readLines() == ["/private/tmp"])
    }

    @Test func aMissingProgramReportsENOENTThroughTheErrorPipe() {
        #expect(throws: PTYChild.SpawnError(errno: ENOENT)) {
            try PTYChild.spawn(path: "/nonexistent/kelpie-program", arguments: ["kelpie-program"])
        }
    }

    @Test func theChildSeesOnlyTheStandardDescriptors() throws {
        let leak = open("/dev/null", O_RDONLY)
        defer { close(leak) }
        #expect(leak > 2)
        let probe = (3 ... 24).map { "[ -e /dev/fd/\($0) ] && echo open:\($0)" }.joined(separator: "; ")

        let child = try PTYChild.spawn(script: "\(probe); echo end")
        defer { child.end() }

        #expect(child.readLines() == ["end"])
    }

    @Test func thePrimarySideIsCloseOnExec() throws {
        let child = try PTYChild.spawn(script: "true")
        defer { child.end() }

        #expect(fcntl(child.primary, F_GETFD) & FD_CLOEXEC != 0)
    }
}

final class PTYChild {
    struct SpawnError: Error, Equatable {
        let errno: Int32
    }

    static let defaultEnvironment = ["PATH=/usr/bin:/bin:/usr/sbin:/sbin", "TERM=dumb", "HOME=/tmp"]

    let primary: Int32
    let pid: pid_t
    private(set) var received: [UInt8] = []

    private init(primary: Int32, pid: pid_t) {
        self.primary = primary
        self.pid = pid
    }

    static func spawn(script: String, cwd: String? = nil, cols: UInt16 = 80, rows: UInt16 = 24) throws -> PTYChild {
        try spawn(path: "/bin/sh", arguments: ["sh", "-c", script], cwd: cwd, cols: cols, rows: rows)
    }

    static func spawn(
        path: String,
        arguments: [String],
        environment: [String] = defaultEnvironment,
        cwd: String? = nil,
        cols: UInt16 = 80,
        rows: UInt16 = 24,
    ) throws -> PTYChild {
        var primary: Int32 = -1
        var pid: pid_t = 0
        let result = withCStrings(arguments) { argv in
            withCStrings(environment) { envp in
                kelpie_pty_spawn(path, argv, envp, cwd, cols, rows, &primary, &pid)
            }
        }
        guard result == 0 else { throw SpawnError(errno: result) }
        return PTYChild(primary: primary, pid: pid)
    }

    /// Every line the child wrote until it exited, without the terminal's carriage returns.
    func readLines(timeout: Duration = .seconds(5)) -> [String] {
        _ = read(timeout: timeout) { _ in false }
        return (String(bytes: received, encoding: .utf8) ?? "").split(separator: "\r\n", omittingEmptySubsequences: true).map(String.init)
    }

    func read(until marker: String, timeout: Duration = .seconds(5)) -> Bool {
        read(timeout: timeout) { (String(bytes: $0, encoding: .utf8) ?? "").contains(marker) }
    }

    /// A session leader that exits with unread output waits for the terminal to drain, so the primary closes before the wait.
    func end() {
        kill(pid, SIGKILL)
        close(primary)
        var status: Int32 = 0
        waitpid(pid, &status, 0)
    }

    private func read(timeout: Duration, found: ([UInt8]) -> Bool) -> Bool {
        if found(received) { return true }
        let deadline = ContinuousClock.now + timeout
        var chunk = [UInt8](repeating: 0, count: 4096)
        while ContinuousClock.now < deadline {
            var descriptor = pollfd(fd: primary, events: Int16(POLLIN), revents: 0)
            let remaining = max(0, Int32((deadline - ContinuousClock.now).components.seconds * 1000) + 1)
            guard poll(&descriptor, 1, remaining) > 0 else { return false }
            let count = chunk.withUnsafeMutableBytes { Darwin.read(primary, $0.baseAddress, $0.count) }
            if count <= 0 { return false }
            received.append(contentsOf: chunk[..<count])
            if found(received) { return true }
        }
        return false
    }
}

private func withCStrings<T>(_ strings: [String], _ body: (UnsafePointer<UnsafeMutablePointer<CChar>?>) -> T) -> T {
    let pointers = strings.map { strdup($0) } + [nil]
    defer { pointers.forEach { free($0) } }
    return pointers.withUnsafeBufferPointer { body($0.baseAddress!) }
}
