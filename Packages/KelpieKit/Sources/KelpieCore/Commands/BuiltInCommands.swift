public extension CommandDescriptor {
    static let newWindow = CommandDescriptor(id: "window.new", title: "New Window")
    static let closeWindow = CommandDescriptor(id: "window.close", title: "Close Window")
    static let quit = CommandDescriptor(id: "app.quit", title: "Quit Kelpie")
    static let newTerminal = CommandDescriptor(id: "terminal.new", title: "New Terminal")
    static let closeTerminal = CommandDescriptor(id: "terminal.close", title: "Close Terminal")
}
