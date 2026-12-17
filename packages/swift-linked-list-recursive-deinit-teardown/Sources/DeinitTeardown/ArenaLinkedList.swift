/// Array-index arena list. Nodes live in a contiguous array; links are indices.
/// Dropping the list releases storage in one array deallocation.
public struct ArenaLinkedList<Element> {
    private struct Node {
        var value: Element
        var next: Int?
    }

    private var nodes: [Node] = []
    private var headIndex: Int?

    public init() {}

    public var isEmpty: Bool {
        headIndex == nil
    }

    public var count: Int {
        var total = 0
        var index = headIndex
        while let current = index {
            total += 1
            index = nodes[current].next
        }
        return total
    }

    public mutating func pushFront(_ value: Element) {
        let index = nodes.count
        nodes.append(Node(value: value, next: headIndex))
        headIndex = index
    }

    public mutating func popFront() -> Element? {
        guard let index = headIndex else {
            return nil
        }
        let node = nodes[index]
        headIndex = node.next
        return node.value
    }

    public func elementsInOrder() -> [Element] {
        var result: [Element] = []
        var index = headIndex
        while let current = index {
            result.append(nodes[current].value)
            index = nodes[current].next
        }
        return result
    }
}
