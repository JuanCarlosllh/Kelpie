// Adapted from Ghostty (https://github.com/ghostty-org/ghostty), MIT licence. See THIRD_PARTY_NOTICES.md.
import AppKit
import Carbon
import GhosttyKit

enum GhosttyInput {
    static func mods(_ flags: NSEvent.ModifierFlags) -> ghostty_input_mods_e {
        var mods = GHOSTTY_MODS_NONE.rawValue
        if flags.contains(.shift) { mods |= GHOSTTY_MODS_SHIFT.rawValue }
        if flags.contains(.control) { mods |= GHOSTTY_MODS_CTRL.rawValue }
        if flags.contains(.option) { mods |= GHOSTTY_MODS_ALT.rawValue }
        if flags.contains(.command) { mods |= GHOSTTY_MODS_SUPER.rawValue }
        if flags.contains(.capsLock) { mods |= GHOSTTY_MODS_CAPS.rawValue }
        let raw = flags.rawValue
        if raw & UInt(NX_DEVICERSHIFTKEYMASK) != 0 { mods |= GHOSTTY_MODS_SHIFT_RIGHT.rawValue }
        if raw & UInt(NX_DEVICERCTLKEYMASK) != 0 { mods |= GHOSTTY_MODS_CTRL_RIGHT.rawValue }
        if raw & UInt(NX_DEVICERALTKEYMASK) != 0 { mods |= GHOSTTY_MODS_ALT_RIGHT.rawValue }
        if raw & UInt(NX_DEVICERCMDKEYMASK) != 0 { mods |= GHOSTTY_MODS_SUPER_RIGHT.rawValue }
        return ghostty_input_mods_e(mods)
    }

    static func flags(_ mods: ghostty_input_mods_e) -> NSEvent.ModifierFlags {
        var flags = NSEvent.ModifierFlags()
        if mods.rawValue & GHOSTTY_MODS_SHIFT.rawValue != 0 { flags.insert(.shift) }
        if mods.rawValue & GHOSTTY_MODS_CTRL.rawValue != 0 { flags.insert(.control) }
        if mods.rawValue & GHOSTTY_MODS_ALT.rawValue != 0 { flags.insert(.option) }
        if mods.rawValue & GHOSTTY_MODS_SUPER.rawValue != 0 { flags.insert(.command) }
        return flags
    }

    private static let mouseButtons = [
        GHOSTTY_MOUSE_LEFT, GHOSTTY_MOUSE_RIGHT, GHOSTTY_MOUSE_MIDDLE, GHOSTTY_MOUSE_EIGHT, GHOSTTY_MOUSE_NINE, GHOSTTY_MOUSE_SIX,
        GHOSTTY_MOUSE_SEVEN, GHOSTTY_MOUSE_FOUR, GHOSTTY_MOUSE_FIVE, GHOSTTY_MOUSE_TEN, GHOSTTY_MOUSE_ELEVEN,
    ]

    static func mouseButton(_ number: Int) -> ghostty_input_mouse_button_e {
        mouseButtons.indices.contains(number) ? mouseButtons[number] : GHOSTTY_MOUSE_UNKNOWN
    }

    static func scrollMods(precise: Bool, phase: NSEvent.Phase) -> ghostty_input_scroll_mods_t {
        let momentum: Int32 = switch phase {
        case .began: 1
        case .stationary: 2
        case .changed: 3
        case .ended: 4
        case .cancelled: 5
        case .mayBegin: 6
        default: 0
        }
        return (precise ? 1 : 0) | momentum << 1
    }

    @MainActor static let cursors: [ghostty_action_mouse_shape_e: NSCursor] = [
        GHOSTTY_MOUSE_SHAPE_DEFAULT: .arrow,
        GHOSTTY_MOUSE_SHAPE_TEXT: .iBeam,
        GHOSTTY_MOUSE_SHAPE_VERTICAL_TEXT: .iBeamCursorForVerticalLayout,
        GHOSTTY_MOUSE_SHAPE_POINTER: .pointingHand,
        GHOSTTY_MOUSE_SHAPE_GRAB: .openHand,
        GHOSTTY_MOUSE_SHAPE_GRABBING: .closedHand,
        GHOSTTY_MOUSE_SHAPE_CROSSHAIR: .crosshair,
        GHOSTTY_MOUSE_SHAPE_CONTEXT_MENU: .contextualMenu,
        GHOSTTY_MOUSE_SHAPE_NOT_ALLOWED: .operationNotAllowed,
        GHOSTTY_MOUSE_SHAPE_W_RESIZE: .columnResize(directions: .left),
        GHOSTTY_MOUSE_SHAPE_E_RESIZE: .columnResize(directions: .right),
        GHOSTTY_MOUSE_SHAPE_EW_RESIZE: .columnResize,
        GHOSTTY_MOUSE_SHAPE_N_RESIZE: .rowResize(directions: .up),
        GHOSTTY_MOUSE_SHAPE_S_RESIZE: .rowResize(directions: .down),
        GHOSTTY_MOUSE_SHAPE_NS_RESIZE: .rowResize,
    ]

    static var keyboardLayoutID: String? {
        guard let source = TISCopyCurrentKeyboardInputSource()?.takeRetainedValue(),
              let pointer = TISGetInputSourceProperty(source, kTISPropertyInputSourceID) else { return nil }
        return Unmanaged<CFString>.fromOpaque(pointer).takeUnretainedValue() as String
    }

    static func keyText(_ text: String?) -> String? {
        guard let text, let first = text.unicodeScalars.first else { return nil }
        return first.value < 0x20 || first.value == 0x7F ? nil : text
    }
}

extension NSEvent {
    func ghosttyKeyEvent(_ action: ghostty_input_action_e, translationMods: NSEvent.ModifierFlags? = nil) -> ghostty_input_key_s {
        var event = ghostty_input_key_s()
        event.action = action
        event.keycode = UInt32(keyCode)
        event.text = nil
        event.composing = false
        event.mods = GhosttyInput.mods(modifierFlags)
        event.consumed_mods = GhosttyInput.mods((translationMods ?? modifierFlags).subtracting([.control, .command]))
        event.unshifted_codepoint = 0
        if type == .keyDown || type == .keyUp, let codepoint = characters(byApplyingModifiers: [])?.unicodeScalars.first {
            event.unshifted_codepoint = codepoint.value
        }
        return event
    }

    var ghosttyCharacters: String? {
        guard let characters else { return nil }
        if characters.count == 1, let scalar = characters.unicodeScalars.first {
            if scalar.value < 0x20 { return self.characters(byApplyingModifiers: modifierFlags.subtracting(.control)) }
            if (0xF700 ... 0xF8FF).contains(scalar.value) { return nil }
        }
        return characters
    }
}
