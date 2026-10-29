// Adapted from Ghostty (https://github.com/ghostty-org/ghostty), MIT licence. See THIRD_PARTY_NOTICES.md.
import AppKit
import GhosttyKit

extension SurfaceView {
    override func keyDown(with event: NSEvent) {
        guard let surface else {
            interpretKeyEvents([event])
            return
        }

        let translationGhostty = GhosttyInput.flags(ghostty_surface_key_translation_mods(surface, GhosttyInput.mods(event.modifierFlags)))
        var translationMods = event.modifierFlags
        for flag in [NSEvent.ModifierFlags.shift, .control, .option, .command] {
            if translationGhostty.contains(flag) { translationMods.insert(flag) } else { translationMods.remove(flag) }
        }
        // AppKit IMEs such as Korean need the original event object when nothing changed.
        let translationEvent = translationMods == event.modifierFlags ? event : NSEvent.keyEvent(
            with: event.type,
            location: event.locationInWindow,
            modifierFlags: translationMods,
            timestamp: event.timestamp,
            windowNumber: event.windowNumber,
            context: nil,
            characters: event.characters(byApplyingModifiers: translationMods) ?? "",
            charactersIgnoringModifiers: event.charactersIgnoringModifiers ?? "",
            isARepeat: event.isARepeat,
            keyCode: event.keyCode,
        ) ?? event

        let action = event.isARepeat ? GHOSTTY_ACTION_REPEAT : GHOSTTY_ACTION_PRESS
        keyTextAccumulator = []
        defer { keyTextAccumulator = nil }
        let markedTextBefore = markedText.length > 0
        let layoutBefore = markedTextBefore ? nil : GhosttyInput.keyboardLayoutID
        lastPerformKeyEvent = nil

        interpretKeyEvents([translationEvent])

        if !markedTextBefore, layoutBefore != GhosttyInput.keyboardLayoutID { return }
        syncPreedit(clearIfNeeded: markedTextBefore)
        let composing = markedText.length > 0 || markedTextBefore

        if markedTextBefore, let list = keyTextAccumulator, !list.isEmpty {
            for text in list where !Self.suppressesComposingControl(text, composing: composing) {
                _ = committedText(action, text: text)
            }
            if Self.replaysAfterCommit(translationEvent) {
                _ = keyAction(action, event: event, translationEvent: translationEvent)
            }
            return
        }

        if let list = keyTextAccumulator, !list.isEmpty {
            for text in list where !Self.suppressesComposingControl(text, composing: composing) {
                _ = keyAction(action, event: event, translationEvent: translationEvent, text: text)
            }
        } else {
            if Self.suppressesComposingControl(event.characters, composing: composing) { return }
            _ = keyAction(action, event: event, translationEvent: translationEvent, text: translationEvent.ghosttyCharacters, composing: composing)
        }
    }

    override func keyUp(with event: NSEvent) {
        _ = keyAction(GHOSTTY_ACTION_RELEASE, event: event)
    }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        guard event.type == .keyDown, focused, let surface else { return false }

        var key = event.ghosttyKeyEvent(GHOSTTY_ACTION_PRESS)
        var flags = ghostty_binding_flags_e(0)
        let isBinding = (event.characters ?? "").withCString { text in
            key.text = text
            return ghostty_surface_key_is_binding(surface, key, &flags)
        }
        if isBinding {
            keyDown(with: event)
            return true
        }

        guard let equivalent = equivalent(for: event), let final = NSEvent.keyEvent(
            with: .keyDown,
            location: event.locationInWindow,
            modifierFlags: event.modifierFlags,
            timestamp: event.timestamp,
            windowNumber: event.windowNumber,
            context: nil,
            characters: equivalent,
            charactersIgnoringModifiers: equivalent,
            isARepeat: event.isARepeat,
            keyCode: event.keyCode,
        ) else { return false }
        keyDown(with: final)
        return true
    }

    private func equivalent(for event: NSEvent) -> String? {
        switch event.charactersIgnoringModifiers {
        case "\r":
            return event.modifierFlags.contains(.control) ? "\r" : nil
        case "/":
            let plainControl = event.modifierFlags.contains(.control) && event.modifierFlags.isDisjoint(with: [.shift, .command, .option])
            return plainControl ? "_" : nil
        default:
            guard event.timestamp != 0 else { return nil }
            guard event.modifierFlags.contains(.command) || event.modifierFlags.contains(.control) else {
                lastPerformKeyEvent = nil
                return nil
            }
            // An unhandled command key comes back here after AppKit dispatch, see doCommand(by:).
            guard let last = lastPerformKeyEvent, last == event.timestamp else {
                lastPerformKeyEvent = event.timestamp
                return nil
            }
            lastPerformKeyEvent = nil
            return event.characters ?? ""
        }
    }

    private static let modifierKeys: [UInt16: ghostty_input_mods_e] = [
        0x39: GHOSTTY_MODS_CAPS,
        0x38: GHOSTTY_MODS_SHIFT, 0x3C: GHOSTTY_MODS_SHIFT,
        0x3B: GHOSTTY_MODS_CTRL, 0x3E: GHOSTTY_MODS_CTRL,
        0x3A: GHOSTTY_MODS_ALT, 0x3D: GHOSTTY_MODS_ALT,
        0x37: GHOSTTY_MODS_SUPER, 0x36: GHOSTTY_MODS_SUPER,
    ]

    private static let rightSideMasks: [UInt16: Int32] = [
        0x3C: NX_DEVICERSHIFTKEYMASK,
        0x3E: NX_DEVICERCTLKEYMASK,
        0x3D: NX_DEVICERALTKEYMASK,
        0x36: NX_DEVICERCMDKEYMASK,
    ]

    override func flagsChanged(with event: NSEvent) {
        guard let mod = Self.modifierKeys[event.keyCode], !hasMarkedText() else { return }
        let held = GhosttyInput.mods(event.modifierFlags).rawValue & mod.rawValue != 0
        let sidePressed = Self.rightSideMasks[event.keyCode].map { event.modifierFlags.rawValue & UInt($0) != 0 } ?? true
        _ = keyAction(held && sidePressed ? GHOSTTY_ACTION_PRESS : GHOSTTY_ACTION_RELEASE, event: event)
    }

    override func doCommand(by _: Selector) {
        if let last = lastPerformKeyEvent, let current = NSApp.currentEvent, last == current.timestamp {
            NSApp.sendEvent(current)
        }
    }

    func keyAction(
        _ action: ghostty_input_action_e,
        event: NSEvent,
        translationEvent: NSEvent? = nil,
        text: String? = nil,
        composing: Bool = false,
    ) -> Bool {
        guard let surface else { return false }
        var key = event.ghosttyKeyEvent(action, translationMods: translationEvent?.modifierFlags)
        key.composing = composing
        guard let text = GhosttyInput.keyText(text) else { return ghostty_surface_key(surface, key) }
        return text.withCString { pointer in
            key.text = pointer
            return ghostty_surface_key(surface, key)
        }
    }

    func committedText(_ action: ghostty_input_action_e, text: String) -> Bool {
        guard let surface else { return false }
        var key = ghostty_input_key_s()
        key.action = action
        key.mods = GHOSTTY_MODS_NONE
        key.consumed_mods = GHOSTTY_MODS_NONE
        return text.withCString { pointer in
            key.text = pointer
            return ghostty_surface_key(surface, key)
        }
    }

    func syncPreedit(clearIfNeeded: Bool = true) {
        guard let surface else { return }
        if markedText.length > 0 {
            let string = markedText.string
            string.withCString { ghostty_surface_preedit(surface, $0, UInt(string.utf8.count)) }
        } else if clearIfNeeded {
            ghostty_surface_preedit(surface, nil, 0)
        }
    }

    static func suppressesComposingControl(_ text: String?, composing: Bool) -> Bool {
        guard composing, let text, text.unicodeScalars.count == 1, let scalar = text.unicodeScalars.first else { return false }
        return scalar.value < 0x20
    }

    private static func replaysAfterCommit(_ event: NSEvent) -> Bool {
        switch event.keyCode {
        case 0x7D, 0x7C, 0x7E: true
        case 0x7B: !event.modifierFlags.isDisjoint(with: [.shift, .control, .option, .command])
        default: false
        }
    }
}
