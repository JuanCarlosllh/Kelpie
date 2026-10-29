public extension [String: String] {
    func rejectUnknown(allowing allowed: String...) throws(CommandError) {
        if let unknown = keys.sorted().first(where: { !allowed.contains($0) }) {
            throw .invalidArguments("unknown argument \(unknown)")
        }
    }
}
