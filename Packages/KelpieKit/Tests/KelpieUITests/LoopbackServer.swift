import Foundation
import Network

/// A real HTTP/1.1 server on 127.0.0.1 for browser tests. Each route answers one request and closes the connection.
final class LoopbackServer: @unchecked Sendable {
    struct Response: Sendable {
        var status = "200 OK"
        var headers: [String: String] = ["Content-Type": "text/html; charset=utf-8"]
        var body: String
        var data: Data?
        var hangs = false
        var echoesUserAgent = false
    }

    private let listener: NWListener
    private let queue = DispatchQueue(label: "LoopbackServer")
    private let box = Routes()
    private let seen = Requests()
    let port: UInt16
    private let scheme: String

    /// Routes that hold the server's own URL, such as an update reply naming a package, are made once the port is known.
    private final class Routes: @unchecked Sendable {
        private let lock = NSLock()
        private var table: [String: Response] = [:]

        var routes: [String: Response] {
            get { lock.withLock { table } }
            set { lock.withLock { table = newValue } }
        }
    }

    private final class Requests: @unchecked Sendable {
        private let lock = NSLock()
        private var paths: [String] = []

        var all: [String] {
            lock.withLock { paths }
        }

        func append(_ path: String) {
            lock.withLock { paths.append(path) }
        }
    }

    /// The path and query of each request, in the order they came.
    var requests: [String] {
        seen.all
    }

    convenience init(routes: [String: Response], identity: SecIdentity? = nil) async throws {
        try await self.init(identity: identity) { _ in routes }
    }

    /// With `identity`, the server speaks TLS, so tests can reach code that accepts only https.
    init(identity: SecIdentity? = nil, routes make: @Sendable (URL) -> [String: Response]) async throws {
        let parameters: NWParameters
        if let identity, let secured = sec_identity_create(identity) {
            let tls = NWProtocolTLS.Options()
            sec_protocol_options_set_local_identity(tls.securityProtocolOptions, secured)
            parameters = NWParameters(tls: tls)
        } else {
            parameters = .tcp
        }
        scheme = identity == nil ? "http" : "https"
        parameters.requiredLocalEndpoint = .hostPort(host: "127.0.0.1", port: .any)
        listener = try NWListener(using: parameters)
        let ready = AsyncStream<UInt16?>.makeStream()
        listener.stateUpdateHandler = { [listener] state in
            switch state {
            case .ready: ready.continuation.yield(listener.port?.rawValue)
            case .failed, .cancelled: ready.continuation.yield(nil)
            default: break
            }
        }
        listener.newConnectionHandler = { [queue, box, seen] connection in Self.serve(connection, routes: box.routes, seen: seen, on: queue) }
        listener.start(queue: queue)
        var iterator = ready.stream.makeAsyncIterator()
        guard let port = await iterator.next() ?? nil else { throw URLError(.cannotConnectToHost) }
        self.port = port
        box.routes = make(URL(string: "\(scheme)://127.0.0.1:\(port)")!)
    }

    func url(_ path: String) -> URL {
        URL(string: "\(scheme)://127.0.0.1:\(port)\(path)")!
    }

    func stop() {
        listener.cancel()
    }

    private static func serve(_ connection: NWConnection, routes: [String: Response], seen: Requests, on queue: DispatchQueue) {
        connection.start(queue: queue)
        connection.receive(minimumIncompleteLength: 1, maximumLength: 65536) { data, _, _, _ in
            let request = data.flatMap { String(data: $0, encoding: .utf8) } ?? ""
            let path = request.split(separator: " ", maxSplits: 2).dropFirst().first.map(String.init) ?? "/"
            let route = path.split(separator: "?").first.map(String.init) ?? path
            seen.append(path)
            let response = routes[route] ?? Response(status: "404 Not Found", body: "<title>Missing</title>")
            guard !response.hangs else { return }
            let agent = request.split(separator: "\r\n").first { $0.lowercased().hasPrefix("user-agent:") }?.dropFirst(11)
            let body = response.data ?? Data((response.echoesUserAgent ? "<title>Agent</title><p>\(agent ?? "")</p>" : response.body).utf8)
            var head = "HTTP/1.1 \(response.status)\r\nContent-Length: \(body.count)\r\nConnection: close\r\n"
            for (name, value) in response.headers { head += "\(name): \(value)\r\n" }
            connection.send(content: Data((head + "\r\n").utf8) + body, completion: .contentProcessed { _ in connection.cancel() })
        }
    }
}
