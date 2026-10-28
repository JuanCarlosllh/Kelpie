public struct AppIdentity: Sendable, Equatable {
    public let version: String
    public let pid: Int32
    public let bundlePath: String

    public init(version: String, pid: Int32, bundlePath: String) {
        self.version = version
        self.pid = pid
        self.bundlePath = bundlePath
    }
}
