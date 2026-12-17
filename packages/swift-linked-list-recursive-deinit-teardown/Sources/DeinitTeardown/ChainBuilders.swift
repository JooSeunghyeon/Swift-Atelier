/// Iterative helpers for building and measuring class-based chains.

public enum ChainBuilders {
    public static func buildRecursiveChain(
        length: Int,
        tracker: DeinitDepthTracker,
        valueOffset: Int = 0
    ) -> RecursiveChainNode? {
        guard length > 0 else {
            return nil
        }
        let head = RecursiveChainNode(value: valueOffset, tracker: tracker)
        var current = head
        var index = 1
        while index < length {
            let node = RecursiveChainNode(value: valueOffset + index, tracker: tracker)
            current.next = node
            current = node
            index += 1
        }
        return head
    }

    public static func buildIterativeChain(
        length: Int,
        tracker: DeinitDepthTracker,
        valueOffset: Int = 0
    ) -> IterativeChainNode? {
        guard length > 0 else {
            return nil
        }
        let head = IterativeChainNode(value: valueOffset, tracker: tracker)
        var current = head
        var index = 1
        while index < length {
            let node = IterativeChainNode(value: valueOffset + index, tracker: tracker)
            current.next = node
            current = node
            index += 1
        }
        return head
    }

    public static func buildUncheckedChain(
        length: Int,
        tracker: DeinitDepthTracker,
        valueOffset: Int = 0
    ) -> UncheckedUnlinkNode? {
        guard length > 0 else {
            return nil
        }
        let head = UncheckedUnlinkNode(value: valueOffset, tracker: tracker)
        var current = head
        var index = 1
        while index < length {
            let node = UncheckedUnlinkNode(value: valueOffset + index, tracker: tracker)
            current.next = node
            current = node
            index += 1
        }
        return head
    }

    public static func buildPlainChain(
        length: Int,
        valueOffset: Int = 0
    ) -> PlainChainNode? {
        guard length > 0 else {
            return nil
        }
        let head = PlainChainNode(value: valueOffset)
        var current = head
        var index = 1
        while index < length {
            let node = PlainChainNode(value: valueOffset + index)
            current.next = node
            current = node
            index += 1
        }
        return head
    }

    public static func buildCountingOnlyChain(
        length: Int,
        tracker: DeinitDepthTracker,
        valueOffset: Int = 0
    ) -> CountingOnlyChainNode? {
        guard length > 0 else {
            return nil
        }
        let head = CountingOnlyChainNode(value: valueOffset, tracker: tracker)
        var current = head
        var index = 1
        while index < length {
            let node = CountingOnlyChainNode(value: valueOffset + index, tracker: tracker)
            current.next = node
            current = node
            index += 1
        }
        return head
    }

    public static func measureCountingOnlyRelease(
        length: Int
    ) -> (maxDepth: Int, deinitCount: Int) {
        let tracker = DeinitDepthTracker()
        var head = buildCountingOnlyChain(length: length, tracker: tracker)
        head = nil
        _ = head
        return (tracker.maxDepth, tracker.deinitCount)
    }

    public static func releasePlainChain(length: Int) {
        var head = buildPlainChain(length: length)
        head = nil
        _ = head
    }

    public static func measureRecursiveRelease(
        length: Int
    ) -> (maxDepth: Int, deinitCount: Int) {
        let tracker = DeinitDepthTracker()
        var head = buildRecursiveChain(length: length, tracker: tracker)
        head = nil
        _ = head
        return (tracker.maxDepth, tracker.deinitCount)
    }

    public static func measureIterativeRelease(
        length: Int
    ) -> (maxDepth: Int, deinitCount: Int) {
        let tracker = DeinitDepthTracker()
        var head = buildIterativeChain(length: length, tracker: tracker)
        head = nil
        _ = head
        return (tracker.maxDepth, tracker.deinitCount)
    }

    public static func measureUncheckedRelease(
        length: Int
    ) -> (maxDepth: Int, deinitCount: Int) {
        let tracker = DeinitDepthTracker()
        var head = buildUncheckedChain(length: length, tracker: tracker)
        head = nil
        _ = head
        return (tracker.maxDepth, tracker.deinitCount)
    }

    public static func countIterativeNodes(_ head: IterativeChainNode?) -> Int {
        var total = 0
        var current = head
        while let node = current {
            total += 1
            current = node.next
        }
        return total
    }

    public static func countUncheckedNodes(_ head: UncheckedUnlinkNode?) -> Int {
        var total = 0
        var current = head
        while let node = current {
            total += 1
            current = node.next
        }
        return total
    }

    public static func valuesFromIterativeChain(_ head: IterativeChainNode?) -> [Int] {
        var values: [Int] = []
        var current = head
        while let node = current {
            values.append(node.value)
            current = node.next
        }
        return values
    }

    public static func buildArenaMatchingIterativeValues(_ values: [Int]) -> ArenaLinkedList<Int> {
        var arena = ArenaLinkedList<Int>()
        var index = values.count - 1
        while index >= 0 {
            arena.pushFront(values[index])
            index -= 1
        }
        return arena
    }

    /// Shared tail of `tailLength` nodes plus one exclusive head. Dropping the
    /// head with uniqueness-checked iterative unlink must leave the tail intact.
    public static func releaseExclusiveHeadPreservingSharedTail(
        tailLength: Int
    ) -> (deinits: Int, maxDepth: Int, remainingTailLength: Int) {
        let tracker = DeinitDepthTracker()
        guard let sharedTail = buildIterativeChain(length: tailLength, tracker: tracker) else {
            return (0, 0, 0)
        }
        var exclusiveHead: IterativeChainNode? = IterativeChainNode(value: -1, tracker: tracker)
        exclusiveHead?.next = sharedTail
        let before = tracker.deinitCount
        exclusiveHead = nil
        let remaining = countIterativeNodes(sharedTail)
        return (tracker.deinitCount - before, tracker.maxDepth, remaining)
    }

    /// Shared tail of `tailLength` nodes plus one exclusive head. Dropping the
    /// head with unchecked unlink truncates the surviving tail.
    public static func releaseExclusiveHeadCuttingSharedTail(
        tailLength: Int
    ) -> (deinits: Int, maxDepth: Int, remainingTailLength: Int) {
        let tracker = DeinitDepthTracker()
        guard let sharedTail = buildUncheckedChain(length: tailLength, tracker: tracker) else {
            return (0, 0, 0)
        }
        var exclusiveHead: UncheckedUnlinkNode? = UncheckedUnlinkNode(value: -1, tracker: tracker)
        exclusiveHead?.next = sharedTail
        let before = tracker.deinitCount
        exclusiveHead = nil
        let remaining = countUncheckedNodes(sharedTail)
        return (tracker.deinitCount - before, tracker.maxDepth, remaining)
    }
}
