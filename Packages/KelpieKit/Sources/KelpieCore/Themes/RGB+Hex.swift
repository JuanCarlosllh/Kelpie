import Foundation

public extension RGB {
    /// `#rrggbb` in either case.
    init?(hex text: String) {
        guard text.count == 7, text.hasPrefix("#"), text.dropFirst().allSatisfy(\.isHexDigit),
              let value = UInt32(text.dropFirst(), radix: 16)
        else { return nil }
        self = .hex(value)
    }

    var hexString: String {
        "#" + [red, green, blue].map { String(format: "%02x", Int((min(max($0, 0), 1) * 255).rounded())) }.joined()
    }
}
