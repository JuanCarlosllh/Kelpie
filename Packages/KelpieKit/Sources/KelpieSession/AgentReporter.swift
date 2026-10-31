import Darwin
import Foundation
import KelpieCore

/// The hooks of an agent reach the host of their terminal through these variables, which the host sets for its program.
public enum AgentReporter {
    public static let socketVariable = "KELPIE_SESSION_SOCKET"
    public static let toolVariable = "KELPIE_SESSION_TOOL"
    public static let inputLimit = 16 << 20

    /// A hook must never hold the agent up, so the whole report gives up after one second and still exits 0.
    public static func startDeadline() {
        signal(SIGALRM) { _ in _exit(0) }
        alarm(1)
    }

    public static func readInput(from handle: FileHandle = .standardInput) -> Data? {
        let data = handle.readDataToEndOfFile()
        return data.count <= inputLimit ? data : nil
    }

    /// The host closes the connection once it applied the report, so waiting for the close keeps the hooks in order.
    public static func send(_ report: AgentReport, to path: String) {
        guard let fd = try? SessionSocket.connect(path) else { return }
        defer { close(fd) }
        let hello = SessionFrame.hello(version: SessionFrame.version, role: .reporter, cols: 0, rows: 0)
        guard (try? SessionSocket.write(fd, hello.encoded + SessionFrame.report(report).encoded)) != nil else { return }
        var byte: UInt8 = 0
        while read(fd, &byte, 1) > 0 {}
    }
}
