// Adapted from Ghostty (https://github.com/ghostty-org/ghostty), MIT licence. See THIRD_PARTY_NOTICES.md.
import AppKit
import GhosttyKit
import KelpieCore

final class SurfaceView: NSView {
    let id: TerminalID
    private(set) var surface: ghostty_surface_t?
    var markedText = NSMutableAttributedString()
    var keyTextAccumulator: [String]?
    var lastPerformKeyEvent: TimeInterval?
    private(set) var focused = false
    private(set) var cursor = NSCursor.iBeam
    var onFocus: (() -> Void)?
    private var windowObservers: [NSObjectProtocol] = []

    init(id: TerminalID) {
        self.id = id
        super.init(frame: NSRect(x: 0, y: 0, width: 800, height: 600))
    }

    @available(*, unavailable)
    required init?(coder _: NSCoder) {
        nil
    }

    override var mouseDownCanMoveWindow: Bool {
        false
    }

    func attach(_ surface: ghostty_surface_t) {
        self.surface = surface
        updateSurfaceSize()
        updateTrackingAreas()
    }

    func detach() {
        removeWindowObservers()
        guard let surface else { return }
        self.surface = nil
        ghostty_surface_free(surface)
    }

    func readText() -> String? {
        guard let surface else { return nil }
        var text = ghostty_text_s()
        let selection = ghostty_selection_s(
            top_left: ghostty_point_s(tag: GHOSTTY_POINT_SCREEN, coord: GHOSTTY_POINT_COORD_TOP_LEFT, x: 0, y: 0),
            bottom_right: ghostty_point_s(tag: GHOSTTY_POINT_SCREEN, coord: GHOSTTY_POINT_COORD_BOTTOM_RIGHT, x: 0, y: 0),
            rectangle: false,
        )
        guard ghostty_surface_read_text(surface, selection, &text) else { return nil }
        defer { ghostty_surface_free_text(surface, &text) }
        return String(cString: text.text)
    }

    func setCursorShape(_ shape: ghostty_action_mouse_shape_e) {
        guard let cursor = GhosttyInput.cursors[shape], cursor !== self.cursor else { return }
        self.cursor = cursor
        window?.invalidateCursorRects(for: self)
    }

    func perform(_ action: String) -> Bool {
        guard let surface else { return false }
        return ghostty_surface_binding_action(surface, action, UInt(action.utf8.count))
    }

    var cellSize: NSSize {
        guard let surface, let window else { return .zero }
        let size = ghostty_surface_size(surface)
        let scale = window.backingScaleFactor
        return NSSize(width: Double(size.cell_width_px) / scale, height: Double(size.cell_height_px) / scale)
    }

    // MARK: Focus

    override var acceptsFirstResponder: Bool {
        true
    }

    override func becomeFirstResponder() -> Bool {
        let result = super.becomeFirstResponder()
        if result {
            setFocus(true)
            onFocus?()
        }
        return result
    }

    override func resignFirstResponder() -> Bool {
        let result = super.resignFirstResponder()
        if result { setFocus(false) }
        return result
    }

    private func setFocus(_ focused: Bool) {
        guard let surface, self.focused != focused else { return }
        self.focused = focused
        ghostty_surface_set_focus(surface, focused)
    }

    // MARK: Size, scale and display

    override func setFrameSize(_ newSize: NSSize) {
        super.setFrameSize(newSize)
        updateSurfaceSize()
    }

    private func updateSurfaceSize() {
        guard let surface else { return }
        let size = convertToBacking(bounds.size)
        ghostty_surface_set_size(surface, UInt32(max(size.width, 1)), UInt32(max(size.height, 1)))
    }

    override func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()
        if let window {
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            layer?.contentsScale = window.backingScaleFactor
            CATransaction.commit()
        }
        guard let surface, frame.width > 0, frame.height > 0 else { return }
        let backing = convertToBacking(frame)
        ghostty_surface_set_content_scale(surface, backing.width / frame.width, backing.height / frame.height)
        updateSurfaceSize()
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        removeWindowObservers()
        updateOcclusion()
        guard let window else { return }
        let center = NotificationCenter.default
        windowObservers = [
            center.addObserver(forName: NSWindow.didChangeOcclusionStateNotification, object: window, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.updateOcclusion() }
            },
            center.addObserver(forName: NSWindow.didChangeScreenNotification, object: window, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated {
                    self?.updateDisplay()
                    self?.viewDidChangeBackingProperties()
                }
            },
        ]
        updateDisplay()
        viewDidChangeBackingProperties()
    }

    private func removeWindowObservers() {
        windowObservers.forEach(NotificationCenter.default.removeObserver)
        windowObservers = []
    }

    override func viewDidHide() {
        super.viewDidHide()
        updateOcclusion()
    }

    override func viewDidUnhide() {
        super.viewDidUnhide()
        updateOcclusion()
    }

    private func updateOcclusion() {
        guard let surface else { return }
        ghostty_surface_set_occlusion(surface, window?.occlusionState.contains(.visible) == true && !isHiddenOrHasHiddenAncestor)
    }

    private func updateDisplay() {
        guard let surface, let number = window?.screen?.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? UInt32 else { return }
        ghostty_surface_set_display_id(surface, number)
    }

    // MARK: Edit menu

    @IBAction func copy(_: Any?) {
        _ = perform("copy_to_clipboard")
    }

    @IBAction func paste(_: Any?) {
        _ = perform("paste_from_clipboard")
    }

    @IBAction override func selectAll(_: Any?) {
        _ = perform("select_all")
    }
}
