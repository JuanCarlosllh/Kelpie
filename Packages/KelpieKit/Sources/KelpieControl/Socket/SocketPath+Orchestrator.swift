import CryptoKit
import Darwin
import Foundation

public extension SocketPath {
    /// Beside the control socket, so each checkout and each smoke copy gets its own. A path too long for that moves to /private/tmp.
    var orchestrator: SocketPath {
        let stem = value.hasSuffix(".sock") ? String(value.dropLast(5)) : value
        if let beside = try? SocketPath(stem + "-orchestrator.sock") { return beside }
        let hash = Insecure.SHA1.hash(data: Data(value.utf8)).prefix(4).map { String(format: "%02x", $0) }.joined()
        return SocketPath(unchecked: "/private/tmp/kelpie-\(getuid())/orchestrator-\(hash).sock")
    }

    private init(unchecked value: String) {
        self.value = value
    }
}
