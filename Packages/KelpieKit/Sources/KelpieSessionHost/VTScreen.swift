import GhosttyVt

public final class VTScreen {
    public var onReply: (([UInt8]) -> Void)?
    private let terminal: GhosttyTerminal

    public init(cols: UInt16, rows: UInt16, scrollbackBytes: Int) {
        var created: GhosttyTerminal?
        let result = ghostty_terminal_new(nil, &created, cols, rows)
        guard result == GHOSTTY_SUCCESS, let created else { preconditionFailure("libghostty-vt refused a \(cols)x\(rows) terminal: \(result)") }
        terminal = created
        var limit = scrollbackBytes
        let reply: GhosttyTerminalWritePtyFn = { _, userdata, data, count in
            guard let userdata, let data else { return }
            Unmanaged<VTScreen>.fromOpaque(userdata).takeUnretainedValue().onReply?(Array(UnsafeBufferPointer(start: data, count: count)))
        }
        check(ghostty_terminal_set(terminal, GHOSTTY_TERMINAL_OPT_SCROLLBACK_MAX_BYTES, &limit))
        check(ghostty_terminal_set(terminal, GHOSTTY_TERMINAL_OPT_USERDATA, Unmanaged.passUnretained(self).toOpaque()))
        check(ghostty_terminal_set(terminal, GHOSTTY_TERMINAL_OPT_WRITE_PTY, unsafeBitCast(reply, to: UnsafeRawPointer.self)))
    }

    deinit {
        ghostty_terminal_free(terminal)
    }

    public var text: String {
        var bytes: [UInt8] = []
        format(GHOSTTY_FORMATTER_FORMAT_PLAIN, unwrap: false, extra: .noState, into: &bytes)
        guard let text = String(validating: bytes, as: UTF8.self) else { preconditionFailure("libghostty-vt formatted invalid UTF-8") }
        return text
    }

    public var size: (cols: UInt16, rows: UInt16) {
        (value(GHOSTTY_TERMINAL_DATA_COLS, UInt16(0)), value(GHOSTTY_TERMINAL_DATA_ROWS, UInt16(0)))
    }

    public var cursor: (column: UInt16, row: UInt16) {
        (value(GHOSTTY_TERMINAL_DATA_CURSOR_X, UInt16(0)), value(GHOSTTY_TERMINAL_DATA_CURSOR_Y, UInt16(0)))
    }

    public var scrollbackRows: Int {
        value(GHOSTTY_TERMINAL_DATA_SCROLLBACK_ROWS, 0)
    }

    public var kittyKeyboardFlags: UInt8 {
        value(GHOSTTY_TERMINAL_DATA_KITTY_KEYBOARD_FLAGS, UInt8(0))
    }

    public func isDECModeSet(_ number: UInt16) -> Bool {
        var mode = GhosttyTerminalModeConfig(mode: ghostty_mode_new(number, false), value: false)
        return ghostty_terminal_get(terminal, GHOSTTY_TERMINAL_DATA_MODE, &mode) == GHOSTTY_SUCCESS && mode.value
    }

    public func write(_ bytes: UnsafeRawBufferPointer) {
        guard let base = bytes.baseAddress else { return }
        ghostty_terminal_vt_write(terminal, base.assumingMemoryBound(to: UInt8.self), bytes.count)
    }

    public func resize(cols: UInt16, rows: UInt16) {
        check(ghostty_terminal_resize(terminal, cols, rows, 0, 0))
    }

    /// RIS and a scrollback clear first, so a resend never doubles history.
    public func snapshot() -> [UInt8] {
        let holding = isDECModeSet(2026), wraps = isDECModeSet(7)
        setDECMode(2026, false)
        setDECMode(7, true)
        defer {
            setDECMode(2026, holding)
            setDECMode(7, wraps)
        }
        var bytes = Array("\u{1B}c\u{1B}[3J".utf8)
        let blankRows = blankRowsAtTheBottom
        // The formatter drops blank rows at the end, and without them the replay pulls scrollback onto the screen.
        if scrollbackRows > 0, blankRows > 0 {
            format(GHOSTTY_FORMATTER_FORMAT_VT, unwrap: true, extra: .stateBeforeContent, into: &bytes)
            bytes += Array("\u{1B}[0m".utf8) + Array(repeating: Array("\r\n".utf8), count: blankRows).joined()
            format(GHOSTTY_FORMATTER_FORMAT_VT, unwrap: true, extra: .stateAfterContent, rows: size.rows - 1 ... size.rows - 1, into: &bytes)
        } else {
            format(GHOSTTY_FORMATTER_FORMAT_VT, unwrap: true, extra: .allState, into: &bytes)
        }
        // Soft-wrapped rows replay through autowrap, so ?7l can only follow the content.
        if !wraps { bytes += Array("\u{1B}[?7l".utf8) }
        return bytes
    }

    private var blankRowsAtTheBottom: Int {
        var text: [UInt8] = []
        format(GHOSTTY_FORMATTER_FORMAT_PLAIN, unwrap: false, extra: .noState, rows: 0 ... size.rows - 1, into: &text)
        return Int(size.rows) - (text.isEmpty ? 0 : text.count(where: { $0 == 0x0A }) + 1)
    }

    private func format(
        _ emit: GhosttyFormatterFormat,
        unwrap: Bool,
        extra: GhosttyFormatterTerminalExtra,
        rows: ClosedRange<UInt16>? = nil,
        into bytes: inout [UInt8],
    ) {
        var options = GhosttyFormatterTerminalOptions()
        options.size = MemoryLayout<GhosttyFormatterTerminalOptions>.size
        options.emit = emit
        options.unwrap = unwrap
        options.trim = true
        options.extra = extra
        var formatter: GhosttyFormatter?
        if var selection = rows.map(activeSelection) {
            withUnsafePointer(to: &selection) { selection in
                options.selection = selection
                check(ghostty_formatter_terminal_new(nil, &formatter, terminal, options))
            }
        } else {
            check(ghostty_formatter_terminal_new(nil, &formatter, terminal, options))
        }
        defer { ghostty_formatter_free(formatter) }
        let append: GhosttyWriterFn = { userdata, data, count in
            guard let userdata, let data else { return false }
            userdata.assumingMemoryBound(to: [UInt8].self).pointee.append(contentsOf: UnsafeBufferPointer(start: data, count: count))
            return true
        }
        withUnsafeMutablePointer(to: &bytes) { output in
            check(ghostty_formatter_format(formatter, GhosttyWriter(write: append, userdata: output)))
        }
    }

    private func activeSelection(_ rows: ClosedRange<UInt16>) -> GhosttySelection {
        GhosttySelection(
            size: MemoryLayout<GhosttySelection>.size,
            start: gridRef(column: 0, row: rows.lowerBound),
            end: gridRef(column: size.cols - 1, row: rows.upperBound),
            rectangle: false,
        )
    }

    private func gridRef(column: UInt16, row: UInt16) -> GhosttyGridRef {
        var ref = GhosttyGridRef()
        ref.size = MemoryLayout<GhosttyGridRef>.size
        let point = GhosttyPoint(tag: GHOSTTY_POINT_TAG_ACTIVE, value: GhosttyPointValue(coordinate: GhosttyPointCoordinate(x: column, y: UInt32(row))))
        check(ghostty_terminal_grid_ref(terminal, point, &ref))
        return ref
    }

    private func setDECMode(_ number: UInt16, _ value: Bool) {
        var mode = GhosttyTerminalModeConfig(mode: ghostty_mode_new(number, false), value: value)
        check(ghostty_terminal_set(terminal, GHOSTTY_TERMINAL_OPT_MODE, &mode))
    }

    private func value<Value>(_ data: GhosttyTerminalData, _ initial: Value) -> Value {
        var result = initial
        withUnsafeMutablePointer(to: &result) { check(ghostty_terminal_get(terminal, data, $0)) }
        return result
    }

    private func check(_ result: GhosttyResult) {
        precondition(result == GHOSTTY_SUCCESS, "libghostty-vt failed with \(result.rawValue)")
    }
}

private extension GhosttyFormatterTerminalExtra {
    // DEFERRED (2026-10-30) — palette off: a headless palette would overwrite the client theme. Replay only OSC 4 overrides later.
    static let allState = sections(beforeContent: true, afterContent: true)
    static let stateBeforeContent = sections(beforeContent: true, afterContent: false)
    static let stateAfterContent = sections(beforeContent: false, afterContent: true)
    static let noState = sections(beforeContent: false, afterContent: false)

    private static func sections(beforeContent before: Bool, afterContent after: Bool) -> Self {
        Self(
            size: MemoryLayout<Self>.size,
            palette: false,
            modes: before,
            scrolling_region: after,
            tabstops: before,
            pwd: after,
            keyboard: after,
            screen: GhosttyFormatterScreenExtra(
                size: MemoryLayout<GhosttyFormatterScreenExtra>.size,
                cursor: after,
                style: after,
                hyperlink: after,
                protection: after,
                kitty_keyboard: after,
                charsets: after,
            ),
        )
    }
}
