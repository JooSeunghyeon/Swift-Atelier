/// Design C (success): Dictionary + doubly linked list with O(1) get/put/evict.
///
/// Node layout:
/// - `next` is a strong reference
/// - `prev` is `unowned(unsafe)` to avoid retain cycles
///
/// Capacity policy: `init(capacity:)` throws `LRUCapacityError.invalidCapacity`
/// when `capacity <= 0` (explicit; no silent unbounded growth, no trap later).
///
/// Teardown: `removeAll` / `deinit` iteratively unlink nodes so large caches
/// (e.g. 200_000 entries) do not recurse through `deinit` and overflow the stack.
public final class LinkedListLRU<Key: Hashable, Value> {
    public enum LRUCapacityError: Error, Equatable, Sendable {
        case invalidCapacity
    }

    private final class Node {
        let key: Key
        var value: Value
        unowned(unsafe) var prev: Node?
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
    public var onEvict: ((Key, Value) -> Void)?

    public var count: Int {
        map.count
    }

    public var isEmpty: Bool {
        map.isEmpty
    }

    public init(capacity: Int) throws {
        guard capacity > 0 else {
            throw LRUCapacityError.invalidCapacity
        }
        self.capacity = capacity
    }

    deinit {
        unlinkAllIteratively()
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

    @discardableResult
    public func removeValue(forKey key: Key) -> Value? {
        guard let node = map.removeValue(forKey: key) else {
            return nil
        }
        unlink(node)
        return node.value
    }

    public func removeAll() {
        unlinkAllIteratively()
        map.removeAll(keepingCapacity: false)
    }

    /// Keys from oldest to newest (deterministic for tests/demo).
    public func keysOldestFirst() -> [Key] {
        var result: [Key] = []
        result.reserveCapacity(map.count)
        var current = head
        while let node = current {
            result.append(node.key)
            current = node.next
        }
        return result
    }

    private func evictOldest() -> (Key, Value)? {
        guard let oldest = head else {
            return nil
        }
        map.removeValue(forKey: oldest.key)
        unlink(oldest)
        onEvict?(oldest.key, oldest.value)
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

    private func unlinkAllIteratively() {
        var current = head
        head = nil
        tail = nil
        while let node = current {
            let next = node.next
            node.prev = nil
            node.next = nil
            current = next
        }
        map.removeAll(keepingCapacity: false)
    }
}
