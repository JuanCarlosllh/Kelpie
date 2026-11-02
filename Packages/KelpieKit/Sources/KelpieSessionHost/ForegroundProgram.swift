import Darwin
import Foundation

/// The program in front of the shell, read from the foreground process group of the device.
enum ForegroundProgram {
    static let quiet: Set<String> = ["sh", "bash", "zsh", "fish", "dash", "ksh", "mksh", "tcsh", "csh", "nu", "xonsh", "elvish", "pwsh", "tmux", "screen"]

    /// A resumed agent runs under `bash -c`, so a quiet leader yields to its busy member with the lowest pid.
    static func name(leader: pid_t, members: [(pid: pid_t, name: String)], shell: String) -> String? {
        let quiet = quiet.union([URL(fileURLWithPath: shell).lastPathComponent])
        let busy = members.filter { !quiet.contains($0.name) }
        return (busy.first { $0.pid == leader } ?? busy.min { $0.pid < $1.pid })?.name
    }
}
