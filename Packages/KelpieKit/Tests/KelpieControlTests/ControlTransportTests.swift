import Darwin
import Foundation
@testable import KelpieControl
import Testing

private struct ClosureResponder: ControlResponding {
    let body: @Sendable (ControlRequest) async -> ControlResponse

    func respond(to request: ControlRequest, receivedAt _: ContinuousClock.Instant) async -> ControlResponse {
        await body(request)
    }
}

private let pong = ControlResponse.pong(version: "test", pid: getpid(), bundlePath: "/test")
private let pongResponder = ClosureResponder { _ in pong }

@Suite(.serialized)
final class ControlTransportTests {
    private let directory = "/tmp/kelpie-test-\(UUID().uuidString.prefix(8))"
    private let path: SocketPath

    init() throws {
        path = try SocketPath(directory + "/c.sock")
    }

    deinit {
        try? FileManager.default.removeItem(atPath: directory)
    }

    private func send(_ request: ControlRequest, timeout: Duration = .seconds(2)) async -> Result<ControlResponse, ControlClientError> {
        await Self.send(request, to: path, timeout: timeout)
    }

    private static func send(
        _ request: ControlRequest,
        to path: SocketPath,
        timeout: Duration = .seconds(2),
    ) async -> Result<ControlResponse, ControlClientError> {
        let client = ControlClient(path: path, timeout: timeout)
        return await withCheckedContinuation { continuation in
            DispatchQueue.global().async {
                continuation.resume(returning: Result { () throws(ControlClientError) in try client.send(request) })
            }
        }
    }

    private func mode(of path: String) -> mode_t {
        var info = stat()
        lstat(path, &info)
        return info.st_mode & 0o777
    }

    @Test func pingMakesAFullRoundTrip() async throws {
        let server = try ControlServer.start(at: path, responder: pongResponder)

        #expect(await send(.ping) == .success(pong))

        await server.shutdown()
    }

    @Test func socketIsOnlyReachableByItsOwner() async throws {
        let server = try ControlServer.start(at: path, responder: pongResponder)

        #expect(mode(of: directory) == 0o700)
        #expect(mode(of: path.value) == 0o600)

        await server.shutdown()
    }

    @Test func staleSocketFromACrashedAppIsReplaced() async throws {
        try FileManager.default.createDirectory(atPath: directory, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
        let orphan = socket(AF_UNIX, SOCK_STREAM, 0)
        var address = POSIXSocket.address(for: path)
        #expect(POSIXSocket.bind(orphan, to: &address) == 0)
        close(orphan)

        let server = try ControlServer.start(at: path, responder: pongResponder)

        #expect(await send(.ping) == .success(pong))
        await server.shutdown()
    }

    @Test func secondServerRefusesToStealALiveSocket() async throws {
        let first = try ControlServer.start(at: path, responder: pongResponder)

        #expect(throws: ControlServerError.alreadyRunning(path: path.value)) {
            try ControlServer.start(at: path, responder: pongResponder)
        }
        #expect(await send(.ping) == .success(pong))

        await first.shutdown()
    }

    @Test func nonSocketFilesAreNeverDeleted() throws {
        try FileManager.default.createDirectory(atPath: directory, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
        FileManager.default.createFile(atPath: path.value, contents: Data("keep".utf8))

        #expect(throws: ControlServerError.notASocket(path: path.value)) {
            try ControlServer.start(at: path, responder: pongResponder)
        }
        #expect(FileManager.default.contents(atPath: path.value) == Data("keep".utf8))
    }

    @Test func sharedDirectoriesAreRefused() throws {
        try FileManager.default.createDirectory(atPath: directory, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o755])

        #expect(throws: ControlServerError.insecureDirectory(path: directory)) {
            try ControlServer.start(at: path, responder: pongResponder)
        }
    }

    @Test func slowAppTimesOutTheClientWithoutCrashingOnTheLateWrite() async throws {
        let server = try ControlServer.start(at: path, responder: ClosureResponder { _ in
            try? await Task.sleep(for: .milliseconds(600))
            return pong
        })

        #expect(await send(.ping, timeout: .milliseconds(200)) == .failure(.timeout))

        await server.shutdown()
        #expect(await send(.ping) == .failure(.unreachable(errno: ENOENT)))
    }

    @Test func oversizedRequestsGetAMalformedReply() async throws {
        let server = try ControlServer.start(at: path, responder: pongResponder)
        let blob = String(repeating: "x", count: 70 * 1024)

        let result = await send(.invoke(id: "window.new", arguments: ["blob": blob]))

        guard case .success(.failure(reason: .malformedRequest)) = result else {
            Issue.record("expected malformedRequest, got \(result)")
            await server.shutdown()
            return
        }
        await server.shutdown()
    }

    @Test func shutdownDeliversInFlightRepliesThenRemovesTheSocket() async throws {
        let (started, signal) = AsyncStream<Void>.makeStream()
        let server = try ControlServer.start(at: path, responder: ClosureResponder { _ in
            signal.yield()
            try? await Task.sleep(for: .milliseconds(300))
            return pong
        })

        let path = path
        async let reply = Self.send(.ping, to: path)
        for await _ in started { break }
        await server.shutdown()

        #expect(await reply == .success(pong))
        #expect(!FileManager.default.fileExists(atPath: path.value))
    }

    @Test func releasedServerStopsListeningInsteadOfSpinning() async throws {
        var server: ControlServer? = try ControlServer.start(at: path, responder: pongResponder)
        #expect(server != nil)
        server = nil

        for _ in 0 ..< 50 where POSIXSocket.probe(path) == .listening {
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(POSIXSocket.probe(path) == .refused)
    }

    @Test func missingSocketIsReportedAsUnreachable() async {
        #expect(await send(.ping) == .failure(.unreachable(errno: ENOENT)))
    }
}
