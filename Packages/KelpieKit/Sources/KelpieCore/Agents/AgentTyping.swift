/// The keys a terminal would send for typed text, Return and Escape, in the keyboard modes the agent turned on.
public enum AgentTyping {
    /// Kitty's flag that disambiguates Escape, and the one that sends Return as a code too.
    static let disambiguate: UInt8 = 1
    static let allKeysAsCodes: UInt8 = 8

    /// Control characters are dropped, so the text can neither end the paste early nor type keys of its own.
    public static func paste(_ text: String, bracketed: Bool) -> [UInt8] {
        let lines = text.replacing("\r\n", with: "\n").replacing("\r", with: "\n")
        let kept = lines.unicodeScalars.filter { $0 == "\n" || $0 == "\t" || !($0.properties.generalCategory == .control) }
        let plain = String(String.UnicodeScalarView(kept))
        guard bracketed else { return Array(plain.replacing("\n", with: " ").utf8) }
        return Array("\u{1B}[200~\(plain)\u{1B}[201~".utf8)
    }

    public static func submit(kittyFlags: UInt8) -> [UInt8] {
        kittyFlags & allKeysAsCodes != 0 ? Array("\u{1B}[13u".utf8) : [0x0D]
    }

    /// Kitty's keyboard protocol keeps the legacy codes for unmodified arrows.
    public static func key(_ key: AgentPanel.Key, kittyFlags: UInt8) -> [UInt8] {
        switch key {
        case .up: Array("\u{1B}[A".utf8)
        case .down: Array("\u{1B}[B".utf8)
        case .enter: submit(kittyFlags: kittyFlags)
        }
    }

    public static func escape(kittyFlags: UInt8) -> [UInt8] {
        kittyFlags & (disambiguate | allKeysAsCodes) != 0 ? Array("\u{1B}[27u".utf8) : [0x1B]
    }
}
