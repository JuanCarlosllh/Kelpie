/// What a file row shows at a width, which leaves out its icon and status letter. The name keeps `minimumName` before the counts show.
struct ChangeRowFit: Equatable {
    static let minimumName = 72.0
    static let minimumFolder = 36.0

    let showsCounts: Bool
    let showsFolder: Bool

    init(width: Double, name: Double, folder: Double, counts: Double, spacing: Double = 6) {
        showsCounts = counts > 0 && width - min(name, Self.minimumName) - spacing >= counts
        let spare = width - name - spacing - (showsCounts ? counts + spacing : 0)
        showsFolder = folder > 0 && spare >= min(folder, Self.minimumFolder)
    }
}
