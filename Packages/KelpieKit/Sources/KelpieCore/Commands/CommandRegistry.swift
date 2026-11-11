@MainActor
public final class CommandRegistry {
    public typealias Handler = @MainActor ([String: String]) async throws -> Void
    public typealias OutputHandler = @MainActor ([String: String]) async throws -> CommandOutput

    public private(set) var descriptors: [CommandDescriptor] = []
    private var handlers: [CommandID: OutputHandler] = [:]
    private var actions: [CommandID: Handler] = [:]

    public init() {}

    public func register(_ descriptor: CommandDescriptor, handler: @escaping Handler) {
        add(descriptor)
        actions[descriptor.id] = handler
    }

    /// For a command whose caller needs an answer, such as the worker it started.
    public func register(answering descriptor: CommandDescriptor, handler: @escaping OutputHandler) {
        add(descriptor)
        handlers[descriptor.id] = handler
    }

    @discardableResult
    public func run(_ id: CommandID, arguments: [String: String] = [:]) async throws -> CommandOutput? {
        if let handler = handlers[id] { return try await handler(arguments) }
        guard let action = actions[id] else { throw CommandError.unknown(id) }
        try await action(arguments)
        return nil
    }

    private func add(_ descriptor: CommandDescriptor) {
        precondition(handlers[descriptor.id] == nil && actions[descriptor.id] == nil, "duplicate command \(descriptor.id.rawValue)")
        descriptors.append(descriptor)
    }
}
