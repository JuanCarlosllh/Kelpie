import Darwin

/// The argv and the exec environment of a process of this user, as `ps -E` reads them.
package enum ProcessArguments {
    /// `KERN_PROCARGS2` gives argc as an Int32, the exec path, NUL padding, argv, then the environment up to an empty string.
    package static func of(_ pid: pid_t) -> (arguments: [String], environment: [String: String])? {
        var mib: [Int32] = [CTL_KERN, KERN_PROCARGS2, pid]
        var size = 0
        guard sysctl(&mib, 3, nil, &size, nil, 0) == 0, size > MemoryLayout<Int32>.size else { return nil }
        var buffer = [UInt8](repeating: 0, count: size)
        guard sysctl(&mib, 3, &buffer, &size, nil, 0) == 0, size > MemoryLayout<Int32>.size else { return nil }
        let count = Int(buffer.withUnsafeBytes { $0.load(as: Int32.self) })
        var index = MemoryLayout<Int32>.size
        while index < size, buffer[index] != 0 { index += 1 }
        while index < size, buffer[index] == 0 { index += 1 }
        var strings: [String] = []
        while index < size {
            let start = index
            while index < size, buffer[index] != 0 { index += 1 }
            guard let string = String(bytes: buffer[start ..< index], encoding: .utf8) else { return nil }
            if strings.count >= count, string.isEmpty { break }
            strings.append(string)
            index += 1
        }
        guard strings.count >= count else { return nil }
        let environment = strings.dropFirst(count).reduce(into: [String: String]()) { variables, entry in
            guard let equals = entry.firstIndex(of: "=") else { return }
            variables[String(entry[..<equals])] = String(entry[entry.index(after: equals)...])
        }
        return (Array(strings.prefix(count)), environment)
    }
}
