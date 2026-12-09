public func applyWithContentUpdate<Element>(
    _ difference: CollectionDifference<Element>,
    to base: [Element],
    newElements: [Element],
    identityPredicate: (Element, Element) -> Bool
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
    for (index, newElement) in newElements.enumerated() {
        if index < result.count && identityPredicate(result[index], newElement) {
            result[index] = newElement
        }
    }
    return .applied(result)
}
