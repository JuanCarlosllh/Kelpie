import CryptoKit
import Foundation

/// An extension's id is its Chrome id, or for a folder the id Chrome would give it, so reinstalling a folder replaces it.
public enum ExtensionID {
    static let letters = Array("abcdefghijklmnop")

    public static func isValid(_ id: String) -> Bool {
        id.count == 32 && id.allSatisfy(letters.contains)
    }

    public static func forFolder(at path: String) -> String {
        let standardized = URL(fileURLWithPath: path).standardizedFileURL.path
        return SHA256.hash(data: Data(standardized.utf8)).prefix(16)
            .map { "\(letters[Int($0 >> 4)])\(letters[Int($0 & 0x0F)])" }
            .joined()
    }
}
