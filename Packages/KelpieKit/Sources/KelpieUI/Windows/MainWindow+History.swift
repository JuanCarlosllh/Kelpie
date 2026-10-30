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
        model.canGoBack = history.canGoBack
        model.canGoForward = history.canGoForward
        toolbar.showHistory(canGoBack: history.canGoBack, canGoForward: history.canGoForward)
    }
}
