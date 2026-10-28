public protocol ControlResponding: Sendable {
    func respond(to request: ControlRequest, receivedAt: ContinuousClock.Instant) async -> ControlResponse
}
