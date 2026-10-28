import Darwin
import GhosttyKit

enum GhosttyProcess {
    static let started: Bool = {
        // Ghostty keeps argv for the life of the process, so it is never freed.
        let argv = UnsafeMutablePointer<UnsafeMutablePointer<CChar>?>.allocate(capacity: 2)
        argv[0] = strdup("kelpie")
        argv[1] = nil
        return ghostty_init(1, argv) == GHOSTTY_SUCCESS
    }()
}
