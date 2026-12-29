/// Failure variant of design C: doubly linked list with *strong* `prev` and `next`.
///
/// When the cache object is released without breaking links, nodes form retain
/// cycles and stored values never deinit (measurable via `CountingBox.liveCount`).
///
/// Used only to demonstrate the leak; production code should use `LinkedListLRU`.
public final class LeakingLinkedListLRU<Key: Hashable, Value> {
    private final class Node {
        let key: Key
        var value: Value
        var prev: Node?
        var next: Node?

        init(key: Key, value: Value) {
            self.key = key
            self.value = value
        }
    }

    private var map: [Key: Node] = [:]
    private var head: Node?
    private var tail: Node?
    public let capacity: Int

    public var count: Int {
        map.count
    }

    public init?(capacity: Int) {
        guard capacity > 0 else {
            return nil
        }
        self.capacity = capacity
    }

    /// Intentionally does NOT unlink nodes — releasing the cache leaves cycles.
    deinit {
        head = nil
        tail = nil
        map.removeAll(keepingCapacity: false)
    }

    public func get(_ key: Key) -> Value? {
        guard let node = map[key] else {
            return nil
        }
        moveToTail(node)
        return node.value
    }

    @discardableResult
    public func put(_ key: Key, value: Value) -> (key: Key, value: Value)? {
        if let existing = map[key] {
            existing.value = value
            moveToTail(existing)
            return nil
        }
        var evicted: (Key, Value)? = nil
        if map.count >= capacity {
            evicted = evictOldest()
        }
        let node = Node(key: key, value: value)
        map[key] = node
        appendToTail(node)
        return evicted
    }

    private func evictOldest() -> (Key, Value)? {
        guard let oldest = head else {
            return nil
        }
        map.removeValue(forKey: oldest.key)
        unlink(oldest)
        return (oldest.key, oldest.value)
    }

    private func appendToTail(_ node: Node) {
        node.prev = nil
        node.next = nil
        if let currentTail = tail {
            currentTail.next = node
            node.prev = currentTail
            tail = node
        } else {
            head = node
            tail = node
        }
    }

    private func moveToTail(_ node: Node) {
        if node === tail {
            return
        }
        unlink(node)
        appendToTail(node)
    }

    private func unlink(_ node: Node) {
        let previous = node.prev
        let next = node.next
        if let previous {
            previous.next = next
        } else {
            head = next
        }
        if let next {
            next.prev = previous
        } else {
            tail = previous
        }
        node.prev = nil
        node.next = nil
    }
}
