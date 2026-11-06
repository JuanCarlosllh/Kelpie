import KelpieCore

/// A colour as a VS Code theme writes it, before it is drawn over its background.
struct RGBA: Equatable, Sendable {
    let red: Double
    let green: Double
    let blue: Double
    let alpha: Double

    init(_ rgb: UInt32, alpha: UInt8 = 0xFF) {
        red = Double((rgb >> 16) & 0xFF) / 255
        green = Double((rgb >> 8) & 0xFF) / 255
        blue = Double(rgb & 0xFF) / 255
        self.alpha = Double(alpha) / 255
    }

    /// `#rgb`, `#rgba`, `#rrggbb` or `#rrggbbaa`.
    init?(hex text: String) {
        let digits = Array(text.dropFirst())
        guard text.hasPrefix("#"), [3, 4, 6, 8].contains(digits.count), digits.allSatisfy(\.isHexDigit) else { return nil }
        let pairs = digits.count <= 4
            ? digits.map { "\($0)\($0)" }
            : stride(from: 0, to: digits.count, by: 2).map { "\(digits[$0])\(digits[$0 + 1])" }
        let bytes = pairs.compactMap { UInt8($0, radix: 16) }
        guard bytes.count == pairs.count else { return nil }
        red = Double(bytes[0]) / 255
        green = Double(bytes[1]) / 255
        blue = Double(bytes[2]) / 255
        alpha = bytes.count == 4 ? Double(bytes[3]) / 255 : 1
    }

    var opaque: RGB {
        Self.rgb(red, green, blue)
    }

    var luminance: Double {
        0.2126 * red + 0.7152 * green + 0.0722 * blue
    }

    func over(_ base: RGB) -> RGB {
        func mix(_ top: Double, _ bottom: Double) -> Double {
            alpha * top + (1 - alpha) * bottom
        }
        return Self.rgb(mix(red, base.red), mix(green, base.green), mix(blue, base.blue))
    }

    /// Whole bytes, so a colour equals the one its hex code reads back as.
    private static func rgb(_ red: Double, _ green: Double, _ blue: Double) -> RGB {
        func byte(_ channel: Double) -> UInt32 {
            UInt32((min(max(channel, 0), 1) * 255).rounded())
        }
        return .hex(byte(red) << 16 | byte(green) << 8 | byte(blue))
    }
}
