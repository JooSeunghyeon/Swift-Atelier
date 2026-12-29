import Testing
@testable import LRUCacheDesign

@Suite("LRU 캐시 eviction·recency 설계 테스트")
struct LRUCacheDesignTests {

    // MARK: - A: NaiveArrayLRU failures

    @Test("Naive: get은 값을 반환하지만 recency를 갱신하지 않아 자주 읽은 키가 퇴출된다")
    func testNaiveGetDoesNotRefreshRecency() {
        let result = Scenarios.runRecencyScenarioOnNaive()
        #expect(result.hitCount == 3)
        #expect(result.missCount == 0)
        #expect(result.evictedKey == "a")
        #expect(result.remainingKeysOldestFirst.sorted() == ["b", "c", "d"])
    }

    @Test("Naive: 기존 키 put은 order 배열에 중복을 넣어 길이가 drift한다")
    func testNaiveUpdateAppendsDuplicateOrderKey() {
        var cache = NaiveArrayLRU<String>(capacity: 3)
        _ = cache.put("x", value: "1")
        _ = cache.put("y", value: "2")
        _ = cache.put("x", value: "1b")
        #expect(cache.count == 2)
        #expect(cache.orderArrayLength == 3)
        #expect(cache.orderKeys == ["x", "y", "x"])
    }

    @Test("Naive: 중복 order 때문에 잘못된 키가 퇴출되고 storage에서 사라진다")
    func testNaiveDuplicateCausesWrongEviction() {
        let drift = Scenarios.runDuplicateDriftOnNaive()
        #expect(drift.orderArrayLength == 7)
        #expect(drift.storageCount == 2)
        #expect(drift.firstEvictedOnOverflow == "hot")
        #expect(drift.stillContainsUpdatedKey == false)
    }

    @Test("Naive: capacity 0 put은 empty removeFirst로 프로세스 종료(트랩)한다")
    func testNaiveCapacityZeroTraps() async {
        await #expect(processExitsWith: .failure) {
            var cache = NaiveArrayLRU<Int>(capacity: 0)
            _ = cache.put("a", value: 1)
        }
    }

    @Test("Naive: 음수 capacity put도 empty removeFirst로 트랩한다")
    func testNaiveNegativeCapacityTraps() async {
        await #expect(processExitsWith: .failure) {
            var cache = NaiveArrayLRU<Int>(capacity: -3)
            _ = cache.put("a", value: 1)
        }
    }

    @Test("Naive: get 누락 키는 nil")
    func testNaiveGetMissingKeyReturnsNil() {
        var cache = NaiveArrayLRU<Int>(capacity: 2)
        _ = cache.put("a", value: 1)
        #expect(cache.get("missing") == nil)
    }

    // MARK: - B: FixedArrayLRU correctness and cost shape

    @Test("Fixed: recency 시나리오에서 b를 퇴출하고 순서는 [c,a,d]")
    func testFixedRecencyScenario() {
        let result = Scenarios.runRecencyScenarioOnFixed()
        #expect(result.evictedKey == "b")
        #expect(result.remainingKeysOldestFirst == ["c", "a", "d"])
        #expect(result.hitCount == 3)
    }

    @Test("Fixed: 같은 키 put은 order를 중복 없이 맨 뒤로 옮긴다")
    func testFixedPutSameKeyDedupsOrder() {
        var cache = FixedArrayLRU<Int>(capacity: 3)
        _ = cache.put("a", value: 1)
        _ = cache.put("b", value: 2)
        _ = cache.put("a", value: 10)
        #expect(cache.count == 2)
        #expect(cache.orderArrayLength == 2)
        #expect(cache.keysOldestFirst == ["b", "a"])
        #expect(cache.get("a") == 10)
        #expect(cache.keysOldestFirst == ["b", "a"])
    }

    @Test("Fixed: capacity 1에서 put이 즉시 이전 키를 퇴출한다")
    func testFixedCapacityOneEvictsImmediately() {
        var cache = FixedArrayLRU<Int>(capacity: 1)
        #expect(cache.put("a", value: 1) == nil)
        #expect(cache.put("b", value: 2) == "a")
        #expect(cache.count == 1)
        #expect(cache.get("a") == nil)
        #expect(cache.get("b") == 2)
    }

    @Test("Fixed: get 누락 키는 nil이고 order를 바꾸지 않는다")
    func testFixedGetMissingKey() {
        var cache = FixedArrayLRU<Int>(capacity: 2)
        _ = cache.put("a", value: 1)
        #expect(cache.get("z") == nil)
        #expect(cache.keysOldestFirst == ["a"])
    }

    @Test("Fixed: 시드 RNG 교차검증이 ReferenceLRU와 일치한다")
    func testFixedRandomizedCrossCheck() {
        #expect(Scenarios.crossCheckFixedAgainstReference(capacity: 16, operations: 2_000, seed: 99))
        #expect(Scenarios.crossCheckFixedAgainstReference(capacity: 5, operations: 1_000, seed: 7))
    }

    @Test("Fixed: removeAll 후 재사용 가능하다")
    func testFixedRemoveAllThenReuse() {
        var cache = FixedArrayLRU<Int>(capacity: 2)
        _ = cache.put("a", value: 1)
        cache.removeAll()
        #expect(cache.count == 0)
        #expect(cache.put("b", value: 2) == nil)
        #expect(cache.get("b") == 2)
    }

    // MARK: - C: LinkedListLRU guarantees

    @Test("Linked: capacity <= 0은 invalidCapacity를 throw한다")
    func testLinkedInvalidCapacityThrows() throws {
        #expect(throws: LinkedListLRU<String, Int>.LRUCapacityError.invalidCapacity) {
            _ = try LinkedListLRU<String, Int>(capacity: 0)
        }
        #expect(throws: LinkedListLRU<String, Int>.LRUCapacityError.invalidCapacity) {
            _ = try LinkedListLRU<String, Int>(capacity: -1)
        }
    }

    @Test("Linked: Leaking 변형은 capacity <= 0에서 nil을 반환한다")
    func testLeakingInvalidCapacityReturnsNil() {
        #expect(LeakingLinkedListLRU<String, Int>(capacity: 0) == nil)
        #expect(LeakingLinkedListLRU<String, Int>(capacity: -5) == nil)
    }

    @Test("Linked: recency 시나리오에서 b 퇴출, 순서 [c,a,d]")
    func testLinkedRecencyScenario() throws {
        let result = try Scenarios.runRecencyScenarioOnLinked()
        #expect(result.evictedKey == "b")
        #expect(result.remainingKeysOldestFirst == ["c", "a", "d"])
    }

    @Test("Linked: put 같은 키 두 번은 값만 갱신하고 count는 유지한다")
    func testLinkedPutSameKeyTwice() throws {
        let cache = try LinkedListLRU<String, Int>(capacity: 2)
        #expect(cache.put("a", value: 1) == nil)
        #expect(cache.put("a", value: 2)?.key == nil)
        #expect(cache.count == 1)
        #expect(cache.get("a") == 2)
    }

    @Test("Linked: get 누락 키는 nil")
    func testLinkedGetMissingKey() throws {
        let cache = try LinkedListLRU<String, Int>(capacity: 2)
        _ = cache.put("a", value: 1)
        #expect(cache.get("missing") == nil)
    }

    @Test("Linked: remove head / middle / tail")
    func testLinkedRemoveHeadMiddleTail() throws {
        let cache = try LinkedListLRU<String, Int>(capacity: 5)
        _ = cache.put("h", value: 1)
        _ = cache.put("m", value: 2)
        _ = cache.put("t", value: 3)
        #expect(cache.removeValue(forKey: "h") == 1)
        #expect(cache.keysOldestFirst() == ["m", "t"])
        #expect(cache.removeValue(forKey: "t") == 3)
        #expect(cache.keysOldestFirst() == ["m"])
        _ = cache.put("x", value: 9)
        _ = cache.put("y", value: 8)
        #expect(cache.removeValue(forKey: "x") == 9)
        #expect(cache.keysOldestFirst() == ["m", "y"])
        #expect(cache.removeValue(forKey: "ghost") == nil)
    }

    @Test("Linked: removeAll 후 재사용")
    func testLinkedRemoveAllThenReuse() throws {
        let cache = try LinkedListLRU<String, Int>(capacity: 3)
        _ = cache.put("a", value: 1)
        _ = cache.put("b", value: 2)
        cache.removeAll()
        #expect(cache.count == 0)
        #expect(cache.keysOldestFirst().isEmpty)
        _ = cache.put("c", value: 3)
        #expect(cache.get("c") == 3)
        #expect(cache.count == 1)
    }

    @Test("Linked: mixed get/put 후 퇴출 순서가 LRU이다")
    func testLinkedEvictionOrderAfterMixedOps() throws {
        let cache = try LinkedListLRU<String, Int>(capacity: 3)
        var evicted: [String] = []
        cache.onEvict = { key, _ in
            evicted.append(key)
        }
        _ = cache.put("a", value: 1)
        _ = cache.put("b", value: 2)
        _ = cache.put("c", value: 3)
        _ = cache.get("a")
        _ = cache.put("d", value: 4)
        _ = cache.get("c")
        _ = cache.put("e", value: 5)
        // [a,b,c] → get a → [b,c,a] → put d evicts b → [c,a,d]
        // → get c → [a,d,c] → put e evicts a → [d,c,e]
        #expect(evicted == ["b", "a"])
        #expect(cache.keysOldestFirst() == ["d", "c", "e"])
    }

    @Test("Linked: put이 퇴출 엔트리를 반환한다")
    func testLinkedPutReturnsEvictedEntry() throws {
        let cache = try LinkedListLRU<String, Int>(capacity: 1)
        #expect(cache.put("a", value: 10) == nil)
        let evicted = cache.put("b", value: 20)
        #expect(evicted?.key == "a")
        #expect(evicted?.value == 10)
    }

    @Test("Linked: 시드 RNG 교차검증이 ReferenceLRU와 일치한다")
    func testLinkedRandomizedCrossCheck() throws {
        #expect(try Scenarios.crossCheckLinkedAgainstReference(capacity: 16, operations: 2_000, seed: 99))
        #expect(try Scenarios.crossCheckLinkedAgainstReference(capacity: 4, operations: 800, seed: 12345))
    }

    @Test("Linked: 강한 prev+next 변형은 캐시 해제 후 값을 누수한다")
    func testLeakingVariantRetainsValues() {
        let live = Scenarios.measureLeakingLiveCount(entryCount: 12)
        #expect(live == 12)
    }

    @Test("Linked: 올바른 설계는 캐시 해제 후 liveCount 0")
    func testCorrectDesignReleasesAllValues() throws {
        let live = try Scenarios.measureCorrectLiveCount(entryCount: 12)
        #expect(live == 0)
    }

    @Test("Linked: 200_000 노드 해제가 크래시 없이 성공한다")
    func testLargeTeardownDoesNotCrash() async {
        await #expect(processExitsWith: .success) {
            let cache = try LinkedListLRU<Int, Int>(capacity: 200_000)
            var index = 0
            while index < 200_000 {
                _ = cache.put(index, value: index)
                index += 1
            }
            cache.removeAll()
        }
    }

    @Test("Linked: capacity 1 경계")
    func testLinkedCapacityOne() throws {
        let cache = try LinkedListLRU<String, Int>(capacity: 1)
        _ = cache.put("only", value: 1)
        #expect(cache.count == 1)
        let evicted = cache.put("next", value: 2)
        #expect(evicted?.key == "only")
        #expect(cache.keysOldestFirst() == ["next"])
    }

    @Test("Fixed capacity <= 0은 precondition 실패로 프로세스 종료")
    func testFixedInvalidCapacityTraps() async {
        await #expect(processExitsWith: .failure) {
            _ = FixedArrayLRU<Int>(capacity: 0)
        }
    }
}
