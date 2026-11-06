import Foundation
import KelpieCore

/// Fetches one file over HTTPS. Nil when the server has no such file.
protocol ThemeFetching: Sendable {
    func fetch(_ url: URL) async throws(CommandError) -> Data?
}

/// Only GitHub's raw files and Open VSX are asked, redirects elsewhere are refused, and no cookie or cache is kept.
final class ThemeTransport: ThemeFetching {
    static let raw = URL(string: "https://raw.githubusercontent.com")!
    static let openVSX = URL(string: "https://open-vsx.org/api")!
    static let hosts: Set = ["raw.githubusercontent.com", "open-vsx.org", "openvsx.eclipsecontent.org"]

    private let session: URLSession

    init() {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 30
        configuration.httpCookieStorage = nil
        configuration.urlCache = nil
        session = URLSession(configuration: configuration, delegate: RedirectGuard(), delegateQueue: nil)
    }

    static func allows(_ url: URL) -> Bool {
        url.scheme == "https" && hosts.contains(url.host()?.lowercased() ?? "")
    }

    func fetch(_ url: URL) async throws(CommandError) -> Data? {
        guard Self.allows(url) else { throw .invalidArguments("Kelpie downloads themes only from GitHub and Open VSX, not \(url.host() ?? "")") }
        var request = URLRequest(url: url, timeoutInterval: 30)
        request.setValue("Kelpie", forHTTPHeaderField: "User-Agent")
        let reply: (Data, URLResponse)
        do {
            reply = try await session.data(for: request)
        } catch {
            throw .invalidArguments("could not reach \(url.host() ?? ""): \(error.localizedDescription)")
        }
        guard let status = (reply.1 as? HTTPURLResponse)?.statusCode else { throw .invalidArguments("\(url.host() ?? "") sent no HTTP reply") }
        if status == 404 { return nil }
        guard status == 200 else { throw .invalidArguments("\(url.host() ?? "") answered \(status) for \(url.lastPathComponent)") }
        return reply.0
    }
}

private final class RedirectGuard: NSObject, URLSessionTaskDelegate, Sendable {
    func urlSession(
        _: URLSession, task _: URLSessionTask, willPerformHTTPRedirection _: HTTPURLResponse, newRequest request: URLRequest,
    ) async -> URLRequest? {
        guard let url = request.url, ThemeTransport.allows(url) else {
            Log.themes.error("Refused a theme download redirect to another host")
            return nil
        }
        return request
    }
}

/// A `.vsix` read with the system unzip one entry at a time into memory, so no file from the archive lands on disk.
final class PackageEntries: Sendable {
    private let folder: URL
    private let archive: URL

    init(_ data: Data) throws(CommandError) {
        folder = FileManager.default.temporaryDirectory.appending(path: "kelpie-vsix-\(UUID().uuidString)")
        archive = folder.appending(path: "package.vsix")
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try data.write(to: archive)
        } catch {
            throw .invalidArguments("could not keep the Open VSX package: \(error.localizedDescription)")
        }
    }

    deinit {
        try? FileManager.default.removeItem(at: folder)
    }

    /// Unzip reads `*`, `?`, `[` and `\` in a name as a pattern, so such a path matches nothing on purpose.
    /// Reading stops one byte past the cap, so an entry that inflates far beyond it never fills the memory.
    func data(_ path: String, cap: Int) throws(CommandError) -> Data? {
        guard !path.contains(where: { "*?[]\\".contains($0) }) else { return nil }
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/unzip")
        process.arguments = ["-p", archive.path, "extension/\(path)"]
        let output = Pipe()
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
        do {
            try process.run()
        } catch {
            throw .invalidArguments("could not run unzip: \(error.localizedDescription)")
        }
        var data = Data()
        while data.count <= cap, let chunk = try? output.fileHandleForReading.read(upToCount: 1 << 16), !chunk.isEmpty {
            data.append(chunk)
        }
        if data.count > cap { process.terminate() }
        process.waitUntilExit()
        guard data.count <= cap else { throw .invalidArguments("\(path) is larger than \(cap >> 20) MiB") }
        return process.terminationStatus == 0 ? data : nil
    }
}
