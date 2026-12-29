/// Design B: Dictionary + Array order with correct recency refresh and dedup.
///
/// Correctness matches `ReferenceLRU`, but every `get`/`put` on an existing key
/// scans `order` with `firstIndex(of:)` then `remove(at:)`, so cost is O(n)
/// in the number of resident keys.
public struct FixedArrayLRU<Value> {
    private var storage: [String: Value] = [:]
    private var order: [String] = []
    public let capacity: Int

    public init(capacity: Int) {
        precondition(capacity > 0, "FixedArrayLRU capacity must be > 0")
        self.capacity = capacity
    }

    public var count: Int {
        storage.count
    }

    public var orderArrayLength: Int {
        order.count
    }

    public var keysOldestFirst: [String] {
        order
    }

    public mutating func get(_ key: String) -> Value? {
        guard let value = storage[key] else {
            return nil
        }
        moveToMostRecent(key)
        return value
    }

    @discardableResult
    public mutating func put(_ key: String, value: Value) -> String? {
        if storage[key] != nil {
            storage[key] = value
            moveToMostRecent(key)
            return nil
        }
        var evicted: String? = nil
        if storage.count >= capacity {
            let victim = order.removeFirst()
            storage.removeValue(forKey: victim)
            evicted = victim
        }
        storage[key] = value
        order.append(key)
        return evicted
    }

    @discardableResult
    public mutating func removeValue(forKey key: String) -> Value? {
        guard let value = storage.removeValue(forKey: key) else {
            return nil
        }
        if let index = order.firstIndex(of: key) {
            order.remove(at: index)
        }
        return value
    }

    public mutating func removeAll() {
        storage.removeAll()
        order.removeAll()
    }

    private mutating func moveToMostRecent(_ key: String) {
        if let index = order.firstIndex(of: key) {
            order.remove(at: index)
        }
        order.append(key)
    }
}
