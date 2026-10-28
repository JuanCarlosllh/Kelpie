import Foundation

public enum CaptureError: Error, Equatable {
    case noWindow
    case renderFailed
}

@MainActor
public protocol WindowCapturing: AnyObject {
    func capture(window: Int?) throws(CaptureError) -> Data
}
