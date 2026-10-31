import Foundation
import GhosttyKit
import KelpieCore

enum UserConfig: Equatable {
    case defaultFiles
    case file(String)
    case none

    static let switchVariable = "KELPIE_GHOSTTY_USER_CONFIG"

    init(environment: [String: String]) {
        self = environment[Self.switchVariable] == "off" ? .none : .defaultFiles
    }
}

final class GhosttyConfig {
    let raw: ghostty_config_t
    let diagnostics: [String]

    static var bundled: URL? {
        Bundle.module.url(forResource: "kelpie", withExtension: "ghostty")
    }

    init(user: UserConfig, settings: URL? = nil, kelpie: URL, reportsDiagnostics: Bool = true) throws(TerminalError) {
        guard FileManager.default.fileExists(atPath: kelpie.path) else {
            Log.terminal.fault("Kelpie's Ghostty config is missing from the app bundle")
            throw .unavailable
        }
        guard GhosttyProcess.started, let raw = ghostty_config_new() else {
            Log.terminal.fault("Ghostty could not start")
            throw .unavailable
        }
        switch user {
        case .defaultFiles: ghostty_config_load_default_files(raw)
        case let .file(path): ghostty_config_load_file(raw, path)
        case .none: break
        }
        ghostty_config_load_recursive_files(raw)
        if let settings { ghostty_config_load_file(raw, settings.path) }
        ghostty_config_load_file(raw, kelpie.path)
        ghostty_config_finalize(raw)
        self.raw = raw
        diagnostics = (0 ..< ghostty_config_diagnostics_count(raw)).map {
            String(cString: ghostty_config_get_diagnostic(raw, $0).message)
        }
        for diagnostic in diagnostics where reportsDiagnostics {
            Log.terminal.warning("Ghostty config: \(diagnostic, privacy: .private)")
        }
    }

    deinit {
        ghostty_config_free(raw)
    }

    func binds(_ key: ghostty_input_key_s) -> Bool {
        ghostty_config_key_is_binding(raw, key)
    }

    func bool(_ option: String) -> Bool? {
        var value = false
        return ghostty_config_get(raw, &value, option, UInt(option.utf8.count)) ? value : nil
    }

    func float(_ option: String) -> Float? {
        var value: Float = 0
        return ghostty_config_get(raw, &value, option, UInt(option.utf8.count)) ? value : nil
    }

    /// Ghostty returns enums as their case name.
    func text(_ option: String) -> String? {
        var value: UnsafePointer<CChar>?
        guard ghostty_config_get(raw, &value, option, UInt(option.utf8.count)), let value else { return nil }
        return String(cString: value)
    }

    func color(_ option: String) -> String? {
        var value = ghostty_config_color_s()
        guard ghostty_config_get(raw, &value, option, UInt(option.utf8.count)) else { return nil }
        return String(format: "#%02x%02x%02x", value.r, value.g, value.b)
    }
}
