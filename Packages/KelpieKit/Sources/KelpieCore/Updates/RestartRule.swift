import Foundation

/// When a staged update may restart Kelpie on its own: never over unsaved edits, and only while nobody uses it.
/// The terminals run on in their session hosts, so a restart only costs the window a moment.
public enum RestartRule {
    public static let idleInFront: TimeInterval = 300
    public static let idleBehind: TimeInterval = 120

    /// `inputIdle` is the time since the last key or pointer event anywhere. `inactiveFor` is how long another app has been in front.
    public static func allows(isActive: Bool, inputIdle: TimeInterval, inactiveFor: TimeInterval, hasUnsavedEdits: Bool) -> Bool {
        guard !hasUnsavedEdits else { return false }
        return isActive ? inputIdle >= idleInFront : inactiveFor >= idleBehind
    }
}
