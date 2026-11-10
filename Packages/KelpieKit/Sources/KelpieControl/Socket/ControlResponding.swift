public protocol ControlResponding: Sendable {
    func respond(to request: ControlRequest, receivedAt: ContinuousClock.Instant) async -> ControlResponse
    /// A reply the caller never got, because it left first.
    func undelivered(_ response: ControlResponse) async
}

public extension ControlResponding {
    func undelivered(_: ControlResponse) async {}
}
