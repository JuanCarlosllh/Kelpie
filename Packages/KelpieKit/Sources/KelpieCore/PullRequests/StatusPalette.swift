/// Gamma-encoded sRGB in 0...1, the form of a hex literal and of SwiftUI's `Color(.sRGB, red:green:blue:)`.
public struct RGB: Sendable, Hashable {
    public let red: Double
    public let green: Double
    public let blue: Double

    public static func hex(_ value: UInt32) -> RGB {
        RGB(red: Double((value >> 16) & 0xFF) / 255, green: Double((value >> 8) & 0xFF) / 255, blue: Double(value & 0xFF) / 255)
    }
}

/// PRMaster's palette. Apple's system yellow, green and orange fall under 2:1 as small marks on light glass.
public enum StatusPalette {
    public static func foreground(_ tint: StatusTint, isDark: Bool, increasedContrast: Bool) -> RGB {
        switch (isDark, increasedContrast) {
        case (false, false): lightStandard(tint)
        case (false, true): lightIncreased(tint)
        case (true, false): darkStandard(tint)
        case (true, true): darkIncreased(tint)
        }
    }

    /// The fill of a prominent orange button, dark enough for its white title in both appearances.
    public static let attentionButton = RGB.hex(0xB35C00)

    /// The filled orange capsule of a count that waits on the user. Its number is dark, since white on orange reads at about 2:1.
    public static func attentionBadge(isDark: Bool, increasedContrast: Bool) -> (fill: RGB, ink: RGB) {
        switch (isDark, increasedContrast) {
        case (false, false): (fill: .hex(0xFF9500), ink: .hex(0x2B1700))
        case (false, true): (fill: .hex(0xFF9500), ink: .hex(0x000000))
        case (true, false): (fill: .hex(0xFF9F0A), ink: .hex(0x2B1700))
        case (true, true): (fill: .hex(0xFFB340), ink: .hex(0x000000))
        }
    }

    private static func lightStandard(_ tint: StatusTint) -> RGB {
        switch tint {
        case .green: .hex(0x17692C)
        case .yellow: .hex(0x6E5200)
        case .blue: .hex(0x0A4FB5)
        case .red: .hex(0xB3000F)
        case .orange: .hex(0x8A4A00)
        case .purple: .hex(0x6639BA)
        case .gray: .hex(0x565659)
        }
    }

    private static func lightIncreased(_ tint: StatusTint) -> RGB {
        switch tint {
        case .green: .hex(0x0B4D1E)
        case .yellow: .hex(0x4A3700)
        case .blue: .hex(0x003480)
        case .red: .hex(0x7A000A)
        case .orange: .hex(0x5E3100)
        case .purple: .hex(0x4C2889)
        case .gray: .hex(0x3A3A3C)
        }
    }

    private static func darkStandard(_ tint: StatusTint) -> RGB {
        switch tint {
        case .green: .hex(0x5FE07F)
        case .yellow: .hex(0xFFD60A)
        case .blue: .hex(0x8FC8FF)
        case .red: .hex(0xFFAFA8)
        case .orange: .hex(0xFFB84D)
        case .purple: .hex(0xD2A8FF)
        case .gray: .hex(0xC7C7CC)
        }
    }

    private static func darkIncreased(_ tint: StatusTint) -> RGB {
        switch tint {
        case .green: .hex(0x7DEB9B)
        case .yellow: .hex(0xFFE566)
        case .blue: .hex(0xB8DBFF)
        case .red: .hex(0xFFC9C4)
        case .orange: .hex(0xFFD394)
        case .purple: .hex(0xE2C5FF)
        case .gray: .hex(0xD6D6DB)
        }
    }
}
