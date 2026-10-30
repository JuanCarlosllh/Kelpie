import Darwin
import Foundation

package enum SessionSocketError: Error, Equatable {
    case pathTooLong(bytes: Int)
    case system(operation: String, errno: Int32)
}

package enum SessionSocket {
    package static let maxPathBytes = 103

    package static func connect(_ path: String) throws(SessionSocketError) -> Int32 {
        let address = try address(for: path)
        let fd = try open()
        guard withSockaddr(address, { Darwin.connect(fd, $0, $1) }) == 0 else {
            let error = errno
            close(fd)
            throw .system(operation: "connect", errno: error)
        }
        return fd
    }

    package static func listen(at path: String) throws(SessionSocketError) -> Int32 {
        let address = try address(for: path)
        let fd = try open()
        guard withSockaddr(address, { Darwin.bind(fd, $0, $1) }) == 0 else {
            let error = errno
            close(fd)
            throw .system(operation: "bind", errno: error)
        }
        guard chmod(path, 0o600) == 0, Darwin.listen(fd, 8) == 0 else {
            let error = errno
            close(fd)
            unlink(path)
            throw .system(operation: "listen", errno: error)
        }
        setNonBlocking(fd)
        return fd
    }

    /// Nil when nobody waits, or when the peer is another user.
    package static func accept(_ listener: Int32) -> Int32? {
        let fd = Darwin.accept(listener, nil, nil)
        guard fd >= 0 else { return nil }
        var uid = uid_t()
        var gid = gid_t()
        guard getpeereid(fd, &uid, &gid) == 0, uid == getuid() else {
            close(fd)
            return nil
        }
        configure(fd)
        setNonBlocking(fd)
        return fd
    }

    package static func setNonBlocking(_ fd: Int32) {
        _ = fcntl(fd, F_SETFL, fcntl(fd, F_GETFL) | O_NONBLOCK)
    }

    /// Writes everything on a blocking descriptor. On a non-blocking one, returns the count written before EAGAIN.
    @discardableResult
    package static func write(_ fd: Int32, _ bytes: some Collection<UInt8>, from offset: Int = 0) throws(SessionSocketError) -> Int {
        var written = offset
        let result: Result<Int, SessionSocketError> = Array(bytes).withUnsafeBytes { buffer in
            while written < buffer.count {
                let count = Darwin.write(fd, buffer.baseAddress! + written, buffer.count - written)
                if count < 0 {
                    let error = errno
                    if error == EINTR { continue }
                    if error == EAGAIN { return .success(written) }
                    return .failure(.system(operation: "write", errno: error))
                }
                written += count
            }
            return .success(written)
        }
        return try result.get()
    }

    private static func open() throws(SessionSocketError) -> Int32 {
        let fd = socket(AF_UNIX, SOCK_STREAM, 0)
        guard fd >= 0 else { throw .system(operation: "socket", errno: errno) }
        configure(fd)
        return fd
    }

    private static func configure(_ fd: Int32) {
        var enabled: Int32 = 1
        setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &enabled, socklen_t(MemoryLayout<Int32>.size))
        _ = fcntl(fd, F_SETFD, FD_CLOEXEC)
    }

    private static func withSockaddr(_ address: sockaddr_un, _ body: (UnsafePointer<sockaddr>, socklen_t) -> Int32) -> Int32 {
        var address = address
        return withUnsafePointer(to: &address) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { body($0, socklen_t(MemoryLayout<sockaddr_un>.size)) }
        }
    }

    private static func address(for path: String) throws(SessionSocketError) -> sockaddr_un {
        let bytes = path.utf8.count
        guard bytes <= maxPathBytes else { throw .pathTooLong(bytes: bytes) }
        var address = sockaddr_un()
        address.sun_len = UInt8(MemoryLayout<sockaddr_un>.size)
        address.sun_family = sa_family_t(AF_UNIX)
        withUnsafeMutableBytes(of: &address.sun_path) { $0.copyBytes(from: path.utf8) }
        return address
    }
}
