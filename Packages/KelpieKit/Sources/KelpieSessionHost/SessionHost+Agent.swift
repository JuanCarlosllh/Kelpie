import Darwin
import Foundation
import KelpieCore
import KelpieSession

extension HostLoop {
    /// Only a process of this terminal may speak for its agent, so tmux, screen and other tabs cannot report here.
    func apply(_ report: AgentReport) {
        guard !ending, let terminalDevice, Self.controllingTerminal(of: report.processID) == terminalDevice else { return }
        setAgent(AgentStatus.after(report, current: agent, now: Date()))
    }

    /// The end of the host keeps the last status, so the app can still resume an agent that the hang-up killed.
    func setAgent(_ next: AgentStatus?) {
        guard next != agent, !ending else { return }
        let previous = agent
        agent = next
        for client in clients.values where client.role == .control {
            enqueue([SessionFrame.agent(next).encoded], to: client)
        }
        if let process = next?.processID, process != previous?.processID { watchAgent(process) }
    }

    func agentExited(_ process: pid_t) {
        if agent?.processID == process { setAgent(nil) }
    }

    /// The exit note is lost for a process that is already gone when the watch lands, so the host checks once.
    private func watchAgent(_ process: pid_t) {
        queue.watchExit(of: process)
        if kill(process, 0) != 0, errno == ESRCH { agentExited(process) }
    }

    static func controllingTerminal(of process: pid_t) -> UInt32? {
        var info = proc_bsdinfo()
        let size = Int32(MemoryLayout<proc_bsdinfo>.size)
        return proc_pidinfo(process, PROC_PIDTBSDINFO, 0, &info, size) == size ? info.e_tdev : nil
    }

    static func terminalDevice(of device: Int32) -> UInt32? {
        guard let name = ptsname(device) else { return nil }
        var info = stat()
        return stat(name, &info) == 0 ? UInt32(bitPattern: info.st_rdev) : nil
    }
}
