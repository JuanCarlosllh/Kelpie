public extension [String: String] {
    func rejectUnknown(allowing allowed: String...) throws(CommandError) {
        if let unknown = keys.sorted().first(where: { !allowed.contains($0) }) {
            throw .invalidArguments("unknown argument \(unknown)")
        }
    }

    mutating func takeFlag(_ key: String) throws(CommandError) -> Bool {
        switch removeValue(forKey: key) {
        case nil, "false": false
        case "true": true
        default: throw .invalidArguments("\(key) must be true or false")
        }
    }
}
