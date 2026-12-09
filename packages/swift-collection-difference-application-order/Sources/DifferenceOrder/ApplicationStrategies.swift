public func applyListedOrder<Element>(
    _ difference: CollectionDifference<Element>,
    to base: [Element]
) -> ApplyOutcome<Element> {
    var result = base
    var step = 0
    for change in difference {
        switch change {
        case let .remove(offset, _, _):
            guard offset >= 0 && offset < result.count else {
                return .indexOutOfRange(step: step, offset: offset)
            }
            result.remove(at: offset)
        case let .insert(offset, element, _):
            guard offset >= 0 && offset <= result.count else {
                return .indexOutOfRange(step: step, offset: offset)
            }
            result.insert(element, at: offset)
        }
        step += 1
    }
    return .applied(result)
}

public func applyReversedOrder<Element>(
    _ difference: CollectionDifference<Element>,
    to base: [Element]
) -> ApplyOutcome<Element> {
    var result = base
    var step = 0
    for change in difference.reversed() {
        switch change {
        case let .remove(offset, _, _):
            guard offset >= 0 && offset < result.count else {
                return .indexOutOfRange(step: step, offset: offset)
            }
            result.remove(at: offset)
        case let .insert(offset, element, _):
            guard offset >= 0 && offset <= result.count else {
                return .indexOutOfRange(step: step, offset: offset)
            }
            result.insert(element, at: offset)
        }
        step += 1
    }
    return .applied(result)
}

public func applyInsertionsFirst<Element>(
    _ difference: CollectionDifference<Element>,
    to base: [Element]
) -> ApplyOutcome<Element> {
    var result = base
    var step = 0
    for change in difference.insertions {
        if case let .insert(offset, element, _) = change {
            guard offset >= 0 && offset <= result.count else {
                return .indexOutOfRange(step: step, offset: offset)
            }
            result.insert(element, at: offset)
            step += 1
        }
    }
    for change in difference.removals {
        if case let .remove(offset, _, _) = change {
            guard offset >= 0 && offset < result.count else {
                return .indexOutOfRange(step: step, offset: offset)
            }
            result.remove(at: offset)
            step += 1
        }
    }
    return .applied(result)
}

public func applyRegroupedRemovesAscendingInsertsDescending<Element>(
    _ difference: CollectionDifference<Element>,
    to base: [Element]
) -> ApplyOutcome<Element> {
    var result = base
    var step = 0
    let removals = difference.removals.sorted { lhs, rhs in
        guard case let .remove(offsetL, _, _) = lhs,
              case let .remove(offsetR, _, _) = rhs else {
            return false
        }
        return offsetL < offsetR
    }
    let insertions = difference.insertions.sorted { lhs, rhs in
        guard case let .insert(offsetL, _, _) = lhs,
              case let .insert(offsetR, _, _) = rhs else {
            return false
        }
        return offsetL > offsetR
    }
    for change in removals {
        if case let .remove(offset, _, _) = change {
            guard offset >= 0 && offset < result.count else {
                return .indexOutOfRange(step: step, offset: offset)
            }
            result.remove(at: offset)
            step += 1
        }
    }
    for change in insertions {
        if case let .insert(offset, element, _) = change {
            guard offset >= 0 && offset <= result.count else {
                return .indexOutOfRange(step: step, offset: offset)
            }
            result.insert(element, at: offset)
            step += 1
        }
    }
    return .applied(result)
}

public func applyViaStdlib<Element>(
    _ difference: CollectionDifference<Element>,
    to base: [Element]
) -> ApplyOutcome<Element> {
    guard let result = base.applying(difference) else {
        return .cannotApply
    }
    return .applied(result)
}
