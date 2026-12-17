import Testing
@testable import DeinitTeardown

#if canImport(Glibc)
import Glibc
#elseif canImport(Darwin)
import Darwin
#endif

@Suite("연결 리스트 재귀·반복 deinit 해제 테스트")
struct DeinitTeardownTests {

    @Test("재귀 해제 깊이: 노드 1개는 최대 깊이 1")
    func testRecursiveReleaseDepthForSingleNode() {
        let measured = ChainBuilders.measureRecursiveRelease(length: 1)
        #expect(measured.maxDepth == 1)
        #expect(measured.deinitCount == 1)
    }

    @Test("재귀 해제 깊이: 노드 10개는 최대 깊이 10")
    func testRecursiveReleaseDepthForTenNodes() {
        let measured = ChainBuilders.measureRecursiveRelease(length: 10)
        #expect(measured.maxDepth == 10)
        #expect(measured.deinitCount == 10)
    }

    @Test("재귀 해제 깊이: 노드 1000개는 최대 깊이 1000")
    func testRecursiveReleaseDepthForThousandNodes() {
        let measured = ChainBuilders.measureRecursiveRelease(length: 1000)
        #expect(measured.maxDepth == 1000)
        #expect(measured.deinitCount == 1000)
    }

    @Test("재귀 해제 deinit 횟수는 노드 수와 같다")
    func testRecursiveReleaseDeinitCountEqualsLength() {
        let measured = ChainBuilders.measureRecursiveRelease(length: 50)
        #expect(measured.deinitCount == 50)
    }

    @Test("반복 해제 깊이: 노드 1개도 최대 깊이 1")
    func testIterativeReleaseDepthForSingleNode() {
        let measured = ChainBuilders.measureIterativeRelease(length: 1)
        #expect(measured.maxDepth == 1)
        #expect(measured.deinitCount == 1)
    }

    @Test("반복 해제 깊이: 노드 2개는 최대 깊이 2")
    func testIterativeReleaseDepthForTwoNodes() {
        let measured = ChainBuilders.measureIterativeRelease(length: 2)
        #expect(measured.maxDepth == 2)
        #expect(measured.deinitCount == 2)
    }

    @Test("반복 해제 깊이: 노드 10개는 최대 깊이 2")
    func testIterativeReleaseDepthForTenNodes() {
        let measured = ChainBuilders.measureIterativeRelease(length: 10)
        #expect(measured.maxDepth == 2)
        #expect(measured.deinitCount == 10)
    }

    @Test("반복 해제 깊이: 노드 1000개는 최대 깊이 2")
    func testIterativeReleaseDepthForThousandNodes() {
        let measured = ChainBuilders.measureIterativeRelease(length: 1000)
        #expect(measured.maxDepth == 2)
        #expect(measured.deinitCount == 1000)
    }

    @Test("반복 해제 깊이는 노드 100000개여도 2로 유지된다")
    func testIterativeReleaseDepthStaysConstantAtHundredThousand() {
        let measured = ChainBuilders.measureIterativeRelease(length: 100_000)
        #expect(measured.maxDepth == 2)
        #expect(measured.deinitCount == 100_000)
    }

    @Test("반복 해제 deinit 횟수는 노드 수와 같다")
    func testIterativeReleaseDeinitCountEqualsLength() {
        let measured = ChainBuilders.measureIterativeRelease(length: 75)
        #expect(measured.deinitCount == 75)
    }

    @Test("검사 없는 반복 해제도 단독 체인에서는 deinit 횟수가 노드 수와 같다")
    func testUncheckedReleaseDeinitCountEqualsLength() {
        let measured = ChainBuilders.measureUncheckedRelease(length: 40)
        #expect(measured.deinitCount == 40)
    }

    @Test("공유 꼬리: 유일성 검사 반복 해제는 deinit 1회이고 꼬리 길이 5를 보존한다")
    func testSharedTailPreservedByIterativeUnlink() {
        let result = ChainBuilders.releaseExclusiveHeadPreservingSharedTail(tailLength: 5)
        #expect(result.deinits == 1)
        #expect(result.remainingTailLength == 5)
    }

    @Test("공유 꼬리: 검사 없는 반복 해제는 꼬리 길이를 1로 자른다")
    func testSharedTailCutByUncheckedUnlink() {
        let result = ChainBuilders.releaseExclusiveHeadCuttingSharedTail(tailLength: 5)
        #expect(result.remainingTailLength == 1)
        #expect(result.deinits == 5)
    }

    @Test("공유 꼬리 보존 시 최대 깊이는 1이다")
    func testSharedTailPreserveMaxDepthIsOne() {
        let result = ChainBuilders.releaseExclusiveHeadPreservingSharedTail(tailLength: 5)
        #expect(result.maxDepth == 1)
    }

    @Test("빈 ArenaLinkedList pop은 nil이다")
    func testArenaEmptyPopReturnsNil() {
        var arena = ArenaLinkedList<Int>()
        #expect(arena.popFront() == nil)
        #expect(arena.isEmpty)
        #expect(arena.count == 0)
    }

    @Test("ArenaLinkedList 노드 1개 push/pop")
    func testArenaSingleNodePushPop() {
        var arena = ArenaLinkedList<Int>()
        arena.pushFront(7)
        #expect(arena.count == 1)
        #expect(arena.popFront() == 7)
        #expect(arena.popFront() == nil)
        #expect(arena.isEmpty)
    }

    @Test("ArenaLinkedList 노드 2개 순서는 pushFront 역순이다")
    func testArenaTwoNodeOrder() {
        var arena = ArenaLinkedList<Int>()
        arena.pushFront(1)
        arena.pushFront(2)
        #expect(arena.elementsInOrder() == [2, 1])
        #expect(arena.popFront() == 2)
        #expect(arena.popFront() == 1)
        #expect(arena.popFront() == nil)
    }

    @Test("ArenaLinkedList count는 순회 길이와 같다")
    func testArenaCountMatchesTraversal() {
        var arena = ArenaLinkedList<String>()
        arena.pushFront("a")
        arena.pushFront("b")
        arena.pushFront("c")
        #expect(arena.count == 3)
        #expect(arena.elementsInOrder() == ["c", "b", "a"])
    }

    @Test("ArenaLinkedList와 IterativeChainNode 순회 값이 같다")
    func testArenaMatchesIterativeChainTraversal() {
        let tracker = DeinitDepthTracker()
        let chain = ChainBuilders.buildIterativeChain(length: 5, tracker: tracker)
        let chainValues = ChainBuilders.valuesFromIterativeChain(chain)
        let arena = ChainBuilders.buildArenaMatchingIterativeValues(chainValues)
        #expect(arena.elementsInOrder() == chainValues)
        #expect(arena.elementsInOrder() == [0, 1, 2, 3, 4])
    }

    @Test("반복 해제 노드 1000000개는 정상 종료하고 최대 깊이는 2다")
    func testIterativeReleaseOneMillionNodesSucceeds() {
        let measured = ChainBuilders.measureIterativeRelease(length: 1_000_000)
        #expect(measured.maxDepth == 2)
        #expect(measured.deinitCount == 1_000_000)
    }

    @Test("길이 0 빌더는 nil을 반환한다")
    func testBuildersReturnNilForZeroLength() {
        let tracker = DeinitDepthTracker()
        #expect(ChainBuilders.buildRecursiveChain(length: 0, tracker: tracker) == nil)
        #expect(ChainBuilders.buildIterativeChain(length: 0, tracker: tracker) == nil)
        #expect(ChainBuilders.buildUncheckedChain(length: 0, tracker: tracker) == nil)
    }

    @Test("IterativeChainNode 값 순회는 삽입 순서를 유지한다")
    func testIterativeChainValuesKeepInsertionOrder() {
        let tracker = DeinitDepthTracker()
        let head = ChainBuilders.buildIterativeChain(
            length: 4,
            tracker: tracker,
            valueOffset: 10
        )
        #expect(ChainBuilders.valuesFromIterativeChain(head) == [10, 11, 12, 13])
        #expect(ChainBuilders.countIterativeNodes(head) == 4)
    }

    @Test("추적기 인스턴스는 테스트마다 독립적이다")
    func testTrackersAreIndependentPerInstance() {
        let first = ChainBuilders.measureRecursiveRelease(length: 3)
        let second = ChainBuilders.measureIterativeRelease(length: 3)
        #expect(first.maxDepth == 3)
        #expect(second.maxDepth == 2)
        #expect(first.deinitCount == 3)
        #expect(second.deinitCount == 3)
    }

    @Test("CountingOnlyChainNode는 next를 건드리지 않고 deinit 횟수만 센다")
    func testCountingOnlyReleaseCountsWithoutDepth() {
        let measured = ChainBuilders.measureCountingOnlyRelease(length: 1000)
        #expect(measured.deinitCount == 1000)
        #expect(measured.maxDepth == 0)
    }

    @Test("길이 0 Plain·CountingOnly 빌더는 nil을 반환한다")
    func testPlainAndCountingBuildersReturnNilForZeroLength() {
        let tracker = DeinitDepthTracker()
        #expect(ChainBuilders.buildPlainChain(length: 0) == nil)
        #expect(ChainBuilders.buildCountingOnlyChain(length: 0, tracker: tracker) == nil)
    }

#if canImport(Glibc) || canImport(Darwin)
    @Test("재귀 해제 대량 체인은 자식 프로세스에서 실패로 종료한다")
    func testRecursiveReleaseLargeChainExitsInChildProcess() async {
        await #expect(processExitsWith: .failure) {
            var head = ChainBuilders.buildRecursiveChain(
                length: 200_000,
                tracker: DeinitDepthTracker()
            )
            head = nil
            _ = head
        }
    }

    @Test("PlainChainNode 1000000개 해제는 자식 프로세스에서 정상 종료한다")
    func testPlainChainOneMillionExitsSuccessfully() async {
        await #expect(processExitsWith: .success) {
            ChainBuilders.releasePlainChain(length: 1_000_000)
        }
    }

    @Test("CountingOnlyChainNode 1000000개 해제는 자식 프로세스에서 정상 종료한다")
    func testCountingOnlyChainOneMillionExitsSuccessfully() async {
        await #expect(processExitsWith: .success) {
            let measured = ChainBuilders.measureCountingOnlyRelease(length: 1_000_000)
            if measured.deinitCount != 1_000_000 {
                fatalError("counting-only deinitCount mismatch")
            }
        }
    }
#endif
}
