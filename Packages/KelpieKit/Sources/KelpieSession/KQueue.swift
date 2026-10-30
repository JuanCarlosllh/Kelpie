import Darwin

package enum KQueueError: Error, Equatable {
    case system(operation: String, errno: Int32)
}

package final class KQueue {
    package let fd: Int32

    package init() throws(KQueueError) {
        fd = kqueue()
        guard fd >= 0 else { throw .system(operation: "kqueue", errno: errno) }
        _ = fcntl(fd, F_SETFD, FD_CLOEXEC)
    }

    deinit {
        close(fd)
    }

    package func watchRead(_ descriptor: Int32) {
        change(ident: UInt(descriptor), filter: EVFILT_READ, flags: EV_ADD)
    }

    package func unwatchRead(_ descriptor: Int32) {
        change(ident: UInt(descriptor), filter: EVFILT_READ, flags: EV_DELETE)
    }

    package func watchWrite(_ descriptor: Int32, enabled: Bool) {
        change(ident: UInt(descriptor), filter: EVFILT_WRITE, flags: EV_ADD | (enabled ? EV_ENABLE : EV_DISABLE))
    }

    /// The signal is ignored by the process, so it only arrives as an event.
    package func watchSignal(_ number: Int32) {
        signal(number, SIG_IGN)
        change(ident: UInt(number), filter: EVFILT_SIGNAL, flags: EV_ADD)
    }

    package func watchExit(of pid: pid_t) {
        change(ident: UInt(pid), filter: EVFILT_PROC, flags: EV_ADD | EV_ONESHOT, fflags: NOTE_EXIT)
    }

    package func startTimer(_ ident: UInt, milliseconds: Int, repeats: Bool = false) {
        change(ident: ident, filter: EVFILT_TIMER, flags: EV_ADD | (repeats ? 0 : EV_ONESHOT), data: milliseconds)
    }

    package func cancelTimer(_ ident: UInt) {
        change(ident: ident, filter: EVFILT_TIMER, flags: EV_DELETE)
    }

    package func wait(timeout: Duration? = nil, _ handle: (kevent) -> Void) throws(KQueueError) {
        var events: [kevent] = Array(repeating: kevent(), count: 32)
        var spec = timespec()
        if let timeout {
            let (seconds, attoseconds) = timeout.components
            spec = timespec(tv_sec: Int(seconds), tv_nsec: Int(attoseconds / 1_000_000_000))
        }
        let count = events.withUnsafeMutableBufferPointer { buffer in
            withUnsafePointer(to: &spec) { deadline in
                kevent(fd, nil, 0, buffer.baseAddress, Int32(buffer.count), timeout == nil ? nil : deadline)
            }
        }
        if count < 0 {
            let error = errno
            if error == EINTR { return }
            throw .system(operation: "kevent", errno: error)
        }
        for event in events[..<Int(count)] {
            handle(event)
        }
    }

    private func change(ident: UInt, filter: Int32, flags: Int32, fflags: UInt32 = 0, data: Int = 0) {
        var event = kevent(ident: ident, filter: Int16(filter), flags: UInt16(flags), fflags: fflags, data: data, udata: nil)
        _ = kevent(fd, &event, 1, nil, 0, nil)
    }
}
