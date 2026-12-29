import LRUCacheDesign

@main
struct LRUCacheBench {
    static func main() {
        print("=== LRUCacheDesign 벤치 (ContinuousClock, release, 비결정) ===\n")
        print("환경마다 수치가 달라진다. Fixed O(n) vs Linked O(1) 상대 크기만 참고한다.\n")

        let capacities = [1_000, 10_000]
        let operationsPerCapacity = 20_000
        let seed: UInt64 = 20261229

        for capacity in capacities {
            print("## capacity=\(capacity) operations=\(operationsPerCapacity)")
            let fixedMs = measureFixed(capacity: capacity, operations: operationsPerCapacity, seed: seed)
            let linkedMs = measureLinked(capacity: capacity, operations: operationsPerCapacity, seed: seed)
            print("FixedArrayLRU:  \(formatMs(fixedMs)) ms")
            print("LinkedListLRU:  \(formatMs(linkedMs)) ms")
            if fixedMs > 0 {
                let ratio = fixedMs / max(linkedMs, 0.001)
                print("ratio Fixed/Linked: \(formatMs(ratio))x")
            }
            print("")
        }
    }

    static func formatMs(_ value: Double) -> String {
        let millis = Int(value)
        let frac = Int((value - Double(millis)) * 1_000.0)
        let clampedFrac = frac < 0 ? 0 : (frac > 999 ? 999 : frac)
        let fracText: String
        if clampedFrac < 10 {
            fracText = "00\(clampedFrac)"
        } else if clampedFrac < 100 {
            fracText = "0\(clampedFrac)"
        } else {
            fracText = "\(clampedFrac)"
        }
        return "\(millis).\(fracText)"
    }

    static func measureFixed(capacity: Int, operations: Int, seed: UInt64) -> Double {
        var cache = FixedArrayLRU<Int>(capacity: capacity)
        var rng = SeededRNG(seed: seed)
        // Fill
        var fill = 0
        while fill < capacity {
            _ = cache.put("k\(fill)", value: fill)
            fill += 1
        }
        // Warmup
        runFixedWorkload(cache: &cache, operations: 200, rng: &rng)
        let clock = ContinuousClock()
        let start = clock.now
        runFixedWorkload(cache: &cache, operations: operations, rng: &rng)
        let end = clock.now
        return durationToMilliseconds(start.duration(to: end))
    }

    static func measureLinked(capacity: Int, operations: Int, seed: UInt64) -> Double {
        let cache = try! LinkedListLRU<String, Int>(capacity: capacity)
        var rng = SeededRNG(seed: seed)
        var fill = 0
        while fill < capacity {
            _ = cache.put("k\(fill)", value: fill)
            fill += 1
        }
        runLinkedWorkload(cache: cache, operations: 200, rng: &rng)
        let clock = ContinuousClock()
        let start = clock.now
        runLinkedWorkload(cache: cache, operations: operations, rng: &rng)
        let end = clock.now
        return durationToMilliseconds(start.duration(to: end))
    }

    static func runFixedWorkload(cache: inout FixedArrayLRU<Int>, operations: Int, rng: inout SeededRNG) {
        var step = 0
        while step < operations {
            let key = "k\(rng.nextInt(upperBound: cache.capacity))"
            if step % 2 == 0 {
                _ = cache.get(key)
            } else {
                _ = cache.put(key, value: step)
            }
            step += 1
        }
    }

    static func runLinkedWorkload(cache: LinkedListLRU<String, Int>, operations: Int, rng: inout SeededRNG) {
        var step = 0
        while step < operations {
            let key = "k\(rng.nextInt(upperBound: cache.capacity))"
            if step % 2 == 0 {
                _ = cache.get(key)
            } else {
                _ = cache.put(key, value: step)
            }
            step += 1
        }
    }

    static func durationToMilliseconds(_ duration: Duration) -> Double {
        let components = duration.components
        let seconds = Double(components.seconds)
        let attoseconds = Double(components.attoseconds)
        return (seconds * 1_000.0) + (attoseconds / 1_000_000_000_000_000.0)
    }
}
