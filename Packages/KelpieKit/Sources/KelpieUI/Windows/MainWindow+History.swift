import AppKit
import KelpieCore

extension MainWindow {
    /// Nothing behind is no error: a second click can run before the first one disables the button.
    func goBack() throws(TerminalError) {
        guard let id = history.goBack() else { return }
        try select(terminal: id)
    }

    func goForward() throws(TerminalError) {
        guard let id = history.goForward() else { return }
        try select(terminal: id)
    }

    func followHistory() {
        history.follow(workspace)
        toolbar.showHistory(canGoBack: history.canGoBack, canGoForward: history.canGoForward)
    }

    /// The up is swallowed with the down, so no terminal program sees half a click.
    func watchSideButtons() {
        _ = NSEvent.addLocalMonitorForEvents(matching: [.otherMouseDown, .otherMouseUp]) { [weak self] event in
            let (number, isDown, windowNumber) = (event.buttonNumber, event.type == .otherMouseDown, event.windowNumber)
            let isTaken = MainActor.assumeIsolated { self?.takeSideButton(number, isDown: isDown, in: windowNumber) ?? false }
            return isTaken ? nil : event
        }
    }

    private func takeSideButton(_ number: Int, isDown: Bool, in windowNumber: Int) -> Bool {
        guard windowNumber == window.windowNumber, let step = HistoryStep(sideButton: number) else { return false }
        if isDown { run(step.command) }
        return true
    }
}
