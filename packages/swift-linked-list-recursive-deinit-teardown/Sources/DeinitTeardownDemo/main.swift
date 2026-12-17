#if canImport(Glibc)
import Glibc
#elseif canImport(Darwin)
import Darwin
#endif
import DeinitTeardown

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
struct DeinitTeardownDemo {
    static func main() {
        print("=== Swift 연결 리스트 재귀·반복 deinit 해제 설계 비교 ===\n")
        var checker = CheckRunner()

        print("## 1. deinit 없음 / next 미접촉 (소규모 결정적 확인)")
        ChainBuilders.releasePlainChain(length: 1000)
        checker.verify(true, "PlainChainNode 1000개 머리 해제 완료")
        let countingOnly = ChainBuilders.measureCountingOnlyRelease(length: 1000)
        checker.verify(
            countingOnly.deinitCount == 1000 && countingOnly.maxDepth == 0,
            "CountingOnly 1000: deinitCount 1000, maxDepth 0"
        )

        print("\n## 2. 재귀 해제 깊이 (deinit에서 next = nil)")
        let recursiveSmall = ChainBuilders.measureRecursiveRelease(length: 10)
        let recursiveMedium = ChainBuilders.measureRecursiveRelease(length: 1000)
        checker.verify(
            recursiveSmall.maxDepth == 10 && recursiveSmall.deinitCount == 10,
            "재귀 노드 10: 최대 깊이 10, deinit 10회"
        )
        checker.verify(
            recursiveMedium.maxDepth == 1000 && recursiveMedium.deinitCount == 1000,
            "재귀 노드 1000: 최대 깊이 1000, deinit 1000회"
        )

        print("\n## 3. 반복 해제 깊이")
        let iterativeSmall = ChainBuilders.measureIterativeRelease(length: 10)
        let iterativeMedium = ChainBuilders.measureIterativeRelease(length: 1000)
        checker.verify(
            iterativeSmall.maxDepth == 2 && iterativeSmall.deinitCount == 10,
            "반복 노드 10: 최대 깊이 2, deinit 10회"
        )
        checker.verify(
            iterativeMedium.maxDepth == 2 && iterativeMedium.deinitCount == 1000,
            "반복 노드 1000: 최대 깊이 2, deinit 1000회"
        )

        print("\n## 4. 공유 꼬리")
        let preserved = ChainBuilders.releaseExclusiveHeadPreservingSharedTail(tailLength: 5)
        let cut = ChainBuilders.releaseExclusiveHeadCuttingSharedTail(tailLength: 5)
        checker.verify(
            preserved.deinits == 1 && preserved.remainingTailLength == 5,
            "유일성 검사 반복 해제: deinit 1회, 꼬리 길이 5 보존"
        )
        checker.verify(
            cut.deinits == 5 && cut.remainingTailLength == 1,
            "검사 없는 반복 해제: deinit 5회, 꼬리 길이 1로 절단"
        )

        print("\n## 5. ArenaLinkedList 경계")
        var empty = ArenaLinkedList<Int>()
        checker.verify(empty.popFront() == nil, "빈 리스트 pop은 nil")
        var single = ArenaLinkedList<Int>()
        single.pushFront(42)
        checker.verify(single.popFront() == 42, "노드 1개 pop 값 42")
        checker.verify(single.popFront() == nil, "노드 1개 이후 pop은 nil")
        var pair = ArenaLinkedList<Int>()
        pair.pushFront(1)
        pair.pushFront(2)
        checker.verify(pair.elementsInOrder() == [2, 1], "노드 2개 순회 [2, 1]")

        print("\n## 6. 아레나와 연결 리스트 순회 동일")
        let tracker = DeinitDepthTracker()
        let chain = ChainBuilders.buildIterativeChain(length: 5, tracker: tracker)
        let chainValues = ChainBuilders.valuesFromIterativeChain(chain)
        let arena = ChainBuilders.buildArenaMatchingIterativeValues(chainValues)
        checker.verify(
            arena.elementsInOrder() == chainValues,
            "아레나 순회와 IterativeChainNode 값 순회가 동일"
        )

        print("\n## 7. 대규모 반복 해제 (결정적 판정만)")
        let large = ChainBuilders.measureIterativeRelease(length: 100_000)
        checker.verify(
            large.maxDepth == 2 && large.deinitCount == 100_000,
            "반복 해제 노드 100000: 최대 깊이 2, deinit 100000회"
        )

        if checker.allPassed {
            print("\nALL_CHECKS_PASSED")
        } else {
            print("\nCHECKS_FAILED")
            exit(1)
        }
    }
}
