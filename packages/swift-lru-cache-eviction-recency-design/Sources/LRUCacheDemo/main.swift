import LRUCacheDesign

struct CheckRunner {
    var allPassed: Bool = true

    mutating func verify(_ condition: Bool, _ message: String) {
        if condition {
            print("PASS: \(message)")
        } else {
            print("FAIL: \(message)")
            allPassed = false
        }
    }
}

@main
struct LRUCacheDemo {
    static func main() {
        print("=== Swift LRU 캐시 eviction·recency 설계 비교 ===\n")
        var checker = CheckRunner()

        print("## 1. NaiveArrayLRU — get이 recency를 갱신하지 않음")
        let naiveRecency = Scenarios.runRecencyScenarioOnNaive()
        print("hits=\(naiveRecency.hitCount) misses=\(naiveRecency.missCount) evicted=\(naiveRecency.evictedKey ?? "nil") remaining=\(naiveRecency.remainingKeysOldestFirst)")
        checker.verify(
            naiveRecency.evictedKey == "a" && naiveRecency.hitCount == 3,
            "자주 읽은 \"a\"가 퇴출됨 (evicted=a, hits=3)"
        )

        print("\n## 2. FixedArrayLRU / LinkedListLRU — recency 갱신 후 \"b\" 퇴출")
        let fixedRecency = Scenarios.runRecencyScenarioOnFixed()
        let linkedRecency: Scenarios.RecencyResult
        do {
            linkedRecency = try Scenarios.runRecencyScenarioOnLinked()
        } catch {
            print("FAIL: LinkedListLRU scenario threw \(error)")
            linkedRecency = Scenarios.RecencyResult(
                evictedKey: nil,
                remainingKeysOldestFirst: [],
                hitCount: 0,
                missCount: 0
            )
            checker.allPassed = false
        }
        print("Fixed:  evicted=\(fixedRecency.evictedKey ?? "nil") order=\(fixedRecency.remainingKeysOldestFirst) hits=\(fixedRecency.hitCount)")
        print("Linked: evicted=\(linkedRecency.evictedKey ?? "nil") order=\(linkedRecency.remainingKeysOldestFirst) hits=\(linkedRecency.hitCount)")
        checker.verify(
            fixedRecency.evictedKey == "b" && fixedRecency.remainingKeysOldestFirst == ["c", "a", "d"],
            "FixedArrayLRU: evicted=b, order=[c, a, d]"
        )
        checker.verify(
            linkedRecency.evictedKey == "b" && linkedRecency.remainingKeysOldestFirst == ["c", "a", "d"],
            "LinkedListLRU: evicted=b, order=[c, a, d]"
        )

        print("\n## 3. NaiveArrayLRU — 중복 order 키로 길이 drift / 잘못된 퇴출")
        let drift = Scenarios.runDuplicateDriftOnNaive()
        print("orderLength=\(drift.orderArrayLength) storageCount=\(drift.storageCount) evicted=\(drift.firstEvictedOnOverflow ?? "nil") stillHasHot=\(drift.stillContainsUpdatedKey)")
        checker.verify(
            drift.orderArrayLength > drift.storageCount,
            "order 배열 길이(\(drift.orderArrayLength)) > storage count(\(drift.storageCount))"
        )
        checker.verify(
            drift.firstEvictedOnOverflow == "hot" && drift.stillContainsUpdatedKey == false,
            "중복 때문에 \"hot\"이 잘못 퇴출되고 storage에서도 사라짐"
        )

        print("\n## 4. capacity <= 0 정책")
        do {
            _ = try LinkedListLRU<String, Int>(capacity: 0)
            checker.verify(false, "LinkedListLRU(capacity: 0)은 throw 해야 함")
        } catch LinkedListLRU<String, Int>.LRUCapacityError.invalidCapacity {
            checker.verify(true, "LinkedListLRU(capacity: 0) throws invalidCapacity")
        } catch {
            checker.verify(false, "예상치 못한 에러: \(error)")
        }
        let leakingNil = LeakingLinkedListLRU<String, Int>(capacity: -1)
        checker.verify(leakingNil == nil, "LeakingLinkedListLRU(capacity: -1) returns nil")
        print("NaiveArrayLRU(capacity: 0): 첫 put에서 empty removeFirst 트랩 (테스트에서 processExitsWith로 확인)")

        print("\n## 5. 강한 prev+next 누수 vs 올바른 LinkedListLRU")
        let leaked = Scenarios.measureLeakingLiveCount(entryCount: 8)
        let correct: Int
        do {
            correct = try Scenarios.measureCorrectLiveCount(entryCount: 8)
        } catch {
            print("FAIL: measureCorrectLiveCount threw \(error)")
            correct = -1
            checker.allPassed = false
        }
        print("leakingLiveCount=\(leaked) correctLiveCount=\(correct)")
        checker.verify(leaked == 8, "LeakingLinkedListLRU 해제 후 CountingBox liveCount=8 (누수)")
        checker.verify(correct == 0, "LinkedListLRU 해제 후 CountingBox liveCount=0")

        print("\n## 6. Fixed/Linked 시드 RNG 교차검증")
        let fixedOK = Scenarios.crossCheckFixedAgainstReference(capacity: 8, operations: 500, seed: 42)
        let linkedOK: Bool
        do {
            linkedOK = try Scenarios.crossCheckLinkedAgainstReference(capacity: 8, operations: 500, seed: 42)
        } catch {
            linkedOK = false
        }
        checker.verify(fixedOK, "FixedArrayLRU matches ReferenceLRU (seed=42, 500 ops)")
        checker.verify(linkedOK, "LinkedListLRU matches ReferenceLRU (seed=42, 500 ops)")

        print("")
        if checker.allPassed {
            print("ALL_CHECKS_PASSED")
        } else {
            print("SOME_CHECKS_FAILED")
        }
    }
}
