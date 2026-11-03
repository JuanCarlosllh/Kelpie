/// SwiftUI can send one more update after the drop, which would leave the marker behind.
struct DropMarker {
    private(set) var slot: Int?
    private var hasDropped = false

    mutating func enter() {
        hasDropped = false
    }

    mutating func move(to slot: Int) {
        guard !hasDropped else { return }
        self.slot = slot
    }

    mutating func exit() {
        slot = nil
    }

    mutating func drop() {
        hasDropped = true
        slot = nil
    }
}
