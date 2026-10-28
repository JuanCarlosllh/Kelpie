enum ExitReason: Int32 {
    case ok = 0
    case appFailure
    case unreachable
    case timeout
    case protocolViolation
    case localIO
}
