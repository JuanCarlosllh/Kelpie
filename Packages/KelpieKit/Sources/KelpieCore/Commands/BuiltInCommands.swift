public extension CommandDescriptor {
    static let closeWindow = CommandDescriptor(id: "window.close", title: "Close Window")
    static let quit = CommandDescriptor(id: "app.quit", title: "Quit Kelpie")
    static let newTerminal = CommandDescriptor(id: "terminal.new", title: "New Terminal")
    static let closeTerminal = CommandDescriptor(id: "terminal.close", title: "Close Terminal")
    static let selectTerminal = CommandDescriptor(id: "terminal.select", title: "Select Terminal")
    static let addProject = CommandDescriptor(id: "project.add", title: "Add Project…")
    static let removeProject = CommandDescriptor(id: "project.remove", title: "Remove Project")
    static let selectSpace = CommandDescriptor(id: "space.select", title: "Select Space")
}
