/// Failure design A: Dictionary + Array order without recency refresh or dedup.
///
/// Bugs intentionally preserved:
/// 1. `get` does not move the key to most-recent.
/// 2. Updating an existing key appends a duplicate into `order`.
/// 3. Eviction uses `order.removeFirst()` which can drop a stale duplicate
///    while leaving the live key, or remove the wrong dictionary entry.
///
/// Capacity policy: `capacity <= 0` is accepted. The first `put` that must
/// evict calls `removeFirst()` on an empty order array and traps
/// (`Fatal error: Can't remove first element from an empty collection`).
public struct NaiveArrayLRU<Value> {
    private var storage: [String: Value] = [:]
    /// Insertion/update order; may contain duplicates after updates.
    private var order: [String] = []
    public let capacity: Int

    public init(capacity: Int) {
        self.capacity = capacity
    }

    public var count: Int {
        storage.count
    }

    public var orderArrayLength: Int {
        order.count
    }

    public var orderKeys: [String] {
        order
    }

    public var storageKeys: Set<String> {
        Set(storage.keys)
    }

    /// Does NOT refresh recency — intentional bug.
    public mutating func get(_ key: String) -> Value? {
        storage[key]
    }

    /// Puts a value. On capacity overflow, removes `order.first` and deletes
    /// that key from storage (even if duplicates remain later in `order`).
    @discardableResult
    public mutating func put(_ key: String, value: Value) -> String? {
        if storage[key] != nil {
            storage[key] = value
            order.append(key)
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
}
