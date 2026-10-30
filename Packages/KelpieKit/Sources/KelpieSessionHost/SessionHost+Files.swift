import Darwin
import Foundation
import KelpieCore
import KelpiePTY
import KelpieSession

extension HostLoop {
    static func prepareFolder(_ folder: String) throws {
        var info = stat()
        guard lstat(folder, &info) == 0 else {
            let error = errno
            guard error == ENOENT else { throw SessionHostError.system(operation: "stat", errno: error) }
            guard mkdir(folder, 0o700) == 0 else { throw SessionHostError.system(operation: "mkdir", errno: errno) }
            return
        }
        let isPrivate = info.st_mode & S_IFMT == S_IFDIR && info.st_uid == getuid() && info.st_mode & 0o077 == 0
        guard isPrivate else { throw SessionHostError.insecureFolder(folder) }
    }

    static func evictStaleSocket(at path: String) throws {
        var info = stat()
        guard lstat(path, &info) == 0 else { return }
        guard info.st_mode & S_IFMT == S_IFSOCK else { throw SessionHostError.notASocket(path) }
        if let fd = try? SessionSocket.connect(path) {
            close(fd)
            throw SessionHostError.alreadyRunning
        }
        unlink(path)
    }

    static func spawn(_ program: (path: String, arguments: [String]), environment: [String: String], cols: UInt16, rows: UInt16) throws -> (Int32, pid_t) {
        var device: Int32 = -1
        var pid: pid_t = 0
        let variables = environment.map { "\($0.key)=\($0.value)" }
        let result = withCStrings(program.arguments) { argv in
            withCStrings(variables) { envp in
                kelpie_pty_spawn(program.path, argv, envp, nil, cols, rows, &device, &pid)
            }
        }
        guard result == 0 else { throw SessionHostError.spawn(errno: result) }
        return (device, pid)
    }

    static func write(_ record: SessionRecord, to path: String) throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        let data = try encoder.encode(record)
        let temporary = path + ".tmp"
        guard FileManager.default.createFile(atPath: temporary, contents: data, attributes: [.posixPermissions: 0o600]),
              rename(temporary, path) == 0
        else {
            unlink(temporary)
            throw SessionHostError.record(path)
        }
    }

    private static func withCStrings<T>(_ strings: [String], _ body: (UnsafePointer<UnsafeMutablePointer<CChar>?>) -> T) -> T {
        let pointers = strings.map { strdup($0) } + [nil]
        defer { pointers.forEach { free($0) } }
        return pointers.withUnsafeBufferPointer { body($0.baseAddress!) }
    }
}
