import Darwin
import Foundation
import KelpieSession

extension HostLoop {
    static let foregroundPause: UInt64 = 50_000_000

    /// A program that prints nothing changes no group the reads can see, so the reap timer rescans.
    func checkForeground(rescan: Bool = false) {
        let group = exitCode == nil ? tcgetpgrp(device) : -1
        guard rescan || group != foregroundGroup else { return }
        foregroundGroup = group
        setForeground(group > 0 ? programName(in: group) : nil)
    }

    /// Asking the device for its group after every read took most of the host's time under heavy output. The first
    /// read after a pause still asks at once, and a timer asks after the last read of a burst.
    func checkForegroundAfterRead() {
        let now = clock_gettime_nsec_np(CLOCK_UPTIME_RAW)
        guard now - foregroundAsked < Self.foregroundPause else {
            foregroundAsked = now
            return checkForeground()
        }
        guard !foregroundTimerRuns else { return }
        foregroundTimerRuns = true
        queue.startTimer(Self.foregroundTimer, milliseconds: Int(Self.foregroundPause / 1_000_000))
    }

    func checkForegroundAfterPause() {
        foregroundTimerRuns = false
        foregroundAsked = clock_gettime_nsec_np(CLOCK_UPTIME_RAW)
        checkForeground()
    }

    func setForeground(_ next: String?) {
        guard next != foreground, !ending else { return }
        foreground = next
        for client in clients.values where client.role == .control {
            enqueue([SessionFrame.foreground(next).encoded], to: client)
        }
    }

    /// Prompt hooks run in the group of a login shell, so there only the shell itself counts.
    private func programName(in group: pid_t) -> String? {
        let members = Self.members(of: group)
        let counted = Self.isLoginShell(group) ? members.filter { $0.pid == group } : members
        return ForegroundProgram.name(leader: group, members: counted, shell: options.shell)
    }

    /// The host and a resumed agent's `exec -a` both start the login shell with a dash before its name.
    static func isLoginShell(_ process: pid_t) -> Bool {
        ProcessArguments.of(process)?.arguments.first?.hasPrefix("-") == true
    }

    static func members(of group: pid_t) -> [(pid: pid_t, name: String)] {
        var pids = [pid_t](repeating: 0, count: 64)
        let bytes = pids.withUnsafeMutableBytes { proc_listpids(UInt32(PROC_PGRP_ONLY), UInt32(group), $0.baseAddress, Int32($0.count)) }
        guard bytes > 0 else { return [] }
        return pids.prefix(Int(bytes) / MemoryLayout<pid_t>.size).compactMap { pid in
            var name = [CChar](repeating: 0, count: 64)
            guard pid > 0, proc_name(pid, &name, UInt32(name.count)) > 0 else { return nil }
            return (pid, name.withUnsafeBufferPointer { String(cString: $0.baseAddress!) })
        }
    }
}
