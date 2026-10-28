import Foundation

enum Output {
    static func print(_ value: some Encodable) {
        FileHandle.standardOutput.write(line(value))
    }

    static func fail(_ failure: CLIFailure) -> Never {
        FileHandle.standardError.write(line(["error": failure]))
        exit(failure.status.rawValue)
    }

    private static func line(_ value: some Encodable) -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        var data = (try? encoder.encode(value)) ?? Data(#"{"error":{"kind":"encoding"}}"#.utf8)
        data.append(0x0A)
        return data
    }
}
