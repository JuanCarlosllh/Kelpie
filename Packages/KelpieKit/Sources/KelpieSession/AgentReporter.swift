/// The hooks of an agent reach the host of their terminal through these variables, which the host sets for its program.
public enum AgentReporter {
    public static let socketVariable = "KELPIE_SESSION_SOCKET"
    public static let toolVariable = "KELPIE_SESSION_TOOL"
}
