public enum ApplyOutcome<Element> {
    case applied([Element])
    case indexOutOfRange(step: Int, offset: Int)
    case cannotApply
}

extension ApplyOutcome: Equatable where Element: Equatable {}
