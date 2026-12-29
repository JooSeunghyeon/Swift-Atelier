/// Deterministic comparison scenarios shared by Demo and Tests.
public enum Scenarios {
    public struct RecencyResult: Equatable, Sendable {
        public let evictedKey: String?
        public let remainingKeysOldestFirst: [String]
        public let hitCount: Int
        public let missCount: Int

        public init(
            evictedKey: String?,
            remainingKeysOldestFirst: [String],
            hitCount: Int,
            missCount: Int
        ) {
            self.evictedKey = evictedKey
            self.remainingKeysOldestFirst = remainingKeysOldestFirst
            self.hitCount = hitCount
            self.missCount = missCount
        }
    }

    public struct DuplicateDriftResult: Equatable, Sendable {
        public let orderArrayLength: Int
        public let storageCount: Int
        public let firstEvictedOnOverflow: String?
        public let stillContainsUpdatedKey: Bool

        public init(
            orderArrayLength: Int,
            storageCount: Int,
            firstEvictedOnOverflow: String?,
            stillContainsUpdatedKey: Bool
        ) {
            self.orderArrayLength = orderArrayLength
            self.storageCount = storageCount
            self.firstEvictedOnOverflow = firstEvictedOnOverflow
            self.stillContainsUpdatedKey = stillContainsUpdatedKey
        }
    }

    /// Fixed scenario: capacity 3, put a/b/c, get "a" three times, put "d".
    /// Correct LRU evicts "b"; naive (no recency refresh) evicts "a".
    public static func runRecencyScenarioOnNaive() -> RecencyResult {
        var cache = NaiveArrayLRU<Int>(capacity: 3)
        _ = cache.put("a", value: 1)
        _ = cache.put("b", value: 2)
        _ = cache.put("c", value: 3)
        var hits = 0
        var misses = 0
        var index = 0
        while index < 3 {
            if cache.get("a") != nil {
                hits += 1
            } else {
                misses += 1
            }
            index += 1
        }
        let evicted = cache.put("d", value: 4)
        return RecencyResult(
            evictedKey: evicted,
            remainingKeysOldestFirst: Array(cache.storageKeys).sorted(),
            hitCount: hits,
            missCount: misses
        )
    }

    public static func runRecencyScenarioOnFixed() -> RecencyResult {
        var cache = FixedArrayLRU<Int>(capacity: 3)
        _ = cache.put("a", value: 1)
        _ = cache.put("b", value: 2)
        _ = cache.put("c", value: 3)
        var hits = 0
        var misses = 0
        var index = 0
        while index < 3 {
            if cache.get("a") != nil {
                hits += 1
            } else {
                misses += 1
            }
            index += 1
        }
        let evicted = cache.put("d", value: 4)
        return RecencyResult(
            evictedKey: evicted,
            remainingKeysOldestFirst: cache.keysOldestFirst,
            hitCount: hits,
            missCount: misses
        )
    }

    public static func runRecencyScenarioOnLinked() throws -> RecencyResult {
        let cache = try LinkedListLRU<String, Int>(capacity: 3)
        _ = cache.put("a", value: 1)
        _ = cache.put("b", value: 2)
        _ = cache.put("c", value: 3)
        var hits = 0
        var misses = 0
        var index = 0
        while index < 3 {
            if cache.get("a") != nil {
                hits += 1
            } else {
                misses += 1
            }
            index += 1
        }
        let evicted = cache.put("d", value: 4)
        return RecencyResult(
            evictedKey: evicted?.key,
            remainingKeysOldestFirst: cache.keysOldestFirst(),
            hitCount: hits,
            missCount: misses
        )
    }

    /// Update the same key repeatedly so naive `order` accumulates duplicates,
    /// then force an eviction and observe wrong victim / length drift.
    public static func runDuplicateDriftOnNaive() -> DuplicateDriftResult {
        var cache = NaiveArrayLRU<Int>(capacity: 2)
        _ = cache.put("hot", value: 1)
        _ = cache.put("cold", value: 2)
        var update = 0
        while update < 5 {
            _ = cache.put("hot", value: 10 + update)
            update += 1
        }
        let orderLengthBefore = cache.orderArrayLength
        let storageBefore = cache.count
        let evicted = cache.put("new", value: 99)
        return DuplicateDriftResult(
            orderArrayLength: orderLengthBefore,
            storageCount: storageBefore,
            firstEvictedOnOverflow: evicted,
            stillContainsUpdatedKey: cache.get("hot") != nil
        )
    }

    public static func measureLeakingLiveCount(entryCount: Int) -> Int {
        CountingBox.resetCounters()
        do {
            let cache = LeakingLinkedListLRU<String, CountingBox>(capacity: entryCount)!
            var index = 0
            while index < entryCount {
                _ = cache.put("k\(index)", value: CountingBox(id: index))
                index += 1
            }
            _ = cache.count
        }
        return CountingBox.liveCount
    }

    public static func measureCorrectLiveCount(entryCount: Int) throws -> Int {
        CountingBox.resetCounters()
        do {
            let cache = try LinkedListLRU<String, CountingBox>(capacity: entryCount)
            var index = 0
            while index < entryCount {
                _ = cache.put("k\(index)", value: CountingBox(id: index))
                index += 1
            }
            _ = cache.count
        }
        return CountingBox.liveCount
    }

    public static func crossCheckFixedAgainstReference(
        capacity: Int,
        operations: Int,
        seed: UInt64
    ) -> Bool {
        var fixed = FixedArrayLRU<Int>(capacity: capacity)
        var reference = ReferenceLRU<Int>(capacity: capacity)
        var rng = SeededRNG(seed: seed)
        var step = 0
        while step < operations {
            let op = rng.nextInt(upperBound: 3)
            let key = "k\(rng.nextInt(upperBound: capacity * 2))"
            if op == 0 {
                let left = fixed.get(key)
                let right = reference.get(key)
                if left != right {
                    return false
                }
            } else if op == 1 {
                let value = rng.nextInt(upperBound: 10_000)
                let left = fixed.put(key, value: value)
                let right = reference.put(key, value: value)
                if left != right {
                    return false
                }
            } else {
                let left = fixed.removeValue(forKey: key)
                let right = reference.removeValue(forKey: key)
                if left != right {
                    return false
                }
            }
            if fixed.keysOldestFirst != reference.keysOldestFirst {
                return false
            }
            if fixed.count != reference.count {
                return false
            }
            step += 1
        }
        return true
    }

    public static func crossCheckLinkedAgainstReference(
        capacity: Int,
        operations: Int,
        seed: UInt64
    ) throws -> Bool {
        let linked = try LinkedListLRU<String, Int>(capacity: capacity)
        var reference = ReferenceLRU<Int>(capacity: capacity)
        var rng = SeededRNG(seed: seed)
        var step = 0
        while step < operations {
            let op = rng.nextInt(upperBound: 3)
            let key = "k\(rng.nextInt(upperBound: capacity * 2))"
            if op == 0 {
                let left = linked.get(key)
                let right = reference.get(key)
                if left != right {
                    return false
                }
            } else if op == 1 {
                let value = rng.nextInt(upperBound: 10_000)
                let left = linked.put(key, value: value)?.key
                let right = reference.put(key, value: value)
                if left != right {
                    return false
                }
            } else {
                let left = linked.removeValue(forKey: key)
                let right = reference.removeValue(forKey: key)
                if left != right {
                    return false
                }
            }
            if linked.keysOldestFirst() != reference.keysOldestFirst {
                return false
            }
            if linked.count != reference.count {
                return false
            }
            step += 1
        }
        return true
    }
}
