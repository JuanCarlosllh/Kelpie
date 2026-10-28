import Darwin
import Foundation

enum SocketError: Error, Equatable {
    case timedOut
    case closed
    case tooLong(bytes: Int)
    case system(operation: String, errno: Int32)
}

enum ProbeResult: Equatable {
    case listening
    case refused
    case failed(errno: Int32)
}

enum POSIXSocket {
    static func address(for path: SocketPath) -> sockaddr_un {
        var address = sockaddr_un()
        address.sun_len = UInt8(MemoryLayout<sockaddr_un>.size)
        address.sun_family = sa_family_t(AF_UNIX)
        withUnsafeMutableBytes(of: &address.sun_path) { $0.copyBytes(from: path.value.utf8) }
        return address
    }

    static func bind(_ fd: Int32, to address: inout sockaddr_un) -> Int32 {
        withUnsafePointer(to: &address) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                Darwin.bind(fd, $0, socklen_t(MemoryLayout<sockaddr_un>.size))
            }
        }
    }

    static func connect(_ fd: Int32, to address: inout sockaddr_un) -> Int32 {
        withUnsafePointer(to: &address) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                Darwin.connect(fd, $0, socklen_t(MemoryLayout<sockaddr_un>.size))
            }
        }
    }

    static func probe(_ path: SocketPath) -> ProbeResult {
        let fd = socket(AF_UNIX, SOCK_STREAM, 0)
        guard fd >= 0 else { return .failed(errno: errno) }
        defer { close(fd) }
        var address = address(for: path)
        if connect(fd, to: &address) == 0 { return .listening }
        let error = errno
        return error == ECONNREFUSED ? .refused : .failed(errno: error)
    }

    static func configure(_ fd: Int32, timeout: Duration) {
        var enabled: Int32 = 1
        setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &enabled, socklen_t(MemoryLayout<Int32>.size))
        _ = fcntl(fd, F_SETFD, FD_CLOEXEC)
        _ = fcntl(fd, F_SETFL, fcntl(fd, F_GETFL) & ~O_NONBLOCK)
        let (seconds, attoseconds) = timeout.components
        var interval = timeval(tv_sec: Int(seconds), tv_usec: Int32(attoseconds / 1_000_000_000_000))
        setsockopt(fd, SOL_SOCKET, SO_RCVTIMEO, &interval, socklen_t(MemoryLayout<timeval>.size))
        setsockopt(fd, SOL_SOCKET, SO_SNDTIMEO, &interval, socklen_t(MemoryLayout<timeval>.size))
    }

    static func readLine(_ fd: Int32, maxBytes: Int) throws(SocketError) -> Data {
        var line = Data()
        var chunk = [UInt8](repeating: 0, count: 64 * 1024)
        while true {
            let count = chunk.withUnsafeMutableBytes { read(fd, $0.baseAddress, $0.count) }
            if count < 0 {
                let error = errno
                if error == EINTR { continue }
                if error == EAGAIN { throw .timedOut }
                throw .system(operation: "read", errno: error)
            }
            if count == 0 { throw .closed }
            if let newline = chunk[..<count].firstIndex(of: 0x0A) {
                line.append(contentsOf: chunk[...newline])
                return line
            }
            line.append(contentsOf: chunk[..<count])
            if line.count > maxBytes { throw .tooLong(bytes: line.count) }
        }
    }

    static func writeAll(_ fd: Int32, _ data: Data) throws(SocketError) {
        var offset = 0
        while offset < data.count {
            let written = data.withUnsafeBytes { write(fd, $0.baseAddress! + offset, $0.count - offset) }
            if written < 0 {
                let error = errno
                if error == EINTR { continue }
                if error == EAGAIN { throw .timedOut }
                throw .system(operation: "write", errno: error)
            }
            offset += written
        }
    }

    static func isSameUser(_ fd: Int32) -> Bool {
        var uid = uid_t()
        var gid = gid_t()
        return getpeereid(fd, &uid, &gid) == 0 && uid == getuid()
    }
}
