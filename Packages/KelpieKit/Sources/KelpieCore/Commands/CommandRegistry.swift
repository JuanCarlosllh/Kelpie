@MainActor
public final class CommandRegistry {
    public typealias Handler = @MainActor ([String: String]) async throws -> Void

    public private(set) var descriptors: [CommandDescriptor] = []
    private var handlers: [CommandID: Handler] = [:]

    public init() {}

    public func register(_ descriptor: CommandDescriptor, handler: @escaping Handler) {
        precondition(handlers[descriptor.id] == nil, "duplicate command \(descriptor.id.rawValue)")
        descriptors.append(descriptor)
        handlers[descriptor.id] = handler
    }

    public func run(_ id: CommandID, arguments: [String: String] = [:]) async throws {
        guard let handler = handlers[id] else { throw CommandError.unknown(id) }
        try await handler(arguments)
    }
}
