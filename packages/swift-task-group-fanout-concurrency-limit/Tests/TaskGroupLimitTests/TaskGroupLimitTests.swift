import Testing
import Foundation
@testable import TaskGroupLimit

@Suite("TaskGroup 동시 실행 한도 및 순서 테스트")
struct TaskGroupLimitTests {
    
    @Test("LimitedResource capacity 0은 거부")
    func testLimitedResourceZeroCapacityRejected() async {
        do {
            _ = try LimitedResource(capacity: 0)
            Issue.record("capacity 0은 실패해야 함")
        } catch let error as ResourceError {
            #expect(error == ResourceError.invalidCapacity)
        } catch {
            Issue.record("예상치 못한 에러 타입")
        }
    }
    
    @Test("LimitedResource capacity 음수는 거부")
    func testLimitedResourceNegativeCapacityRejected() async {
        do {
            _ = try LimitedResource(capacity: -1)
            Issue.record("capacity 음수는 실패해야 함")
        } catch let error as ResourceError {
            #expect(error == ResourceError.invalidCapacity)
        } catch {
            Issue.record("예상치 못한 에러 타입")
        }
    }
    
    @Test("LimitedResource acquire와 release는 inFlight 갱신")
    func testLimitedResourceAcquireReleaseUpdatesInFlight() async throws {
        let resource = try LimitedResource(capacity: 2)
        try await resource.acquire(index: 0)
        #expect(await resource.getInFlight() == 1)
        try await resource.acquire(index: 1)
        #expect(await resource.getInFlight() == 2)
        await resource.release()
        #expect(await resource.getInFlight() == 1)
        await resource.release()
        #expect(await resource.getInFlight() == 0)
    }
    
    @Test("LimitedResource completedCount 추적")
    func testLimitedResourceCompletedCount() async throws {
        let resource = try LimitedResource(capacity: 2)
        try await resource.acquire(index: 0)
        await resource.release()
        #expect(await resource.getCompletedCount() == 1)
        try await resource.acquire(index: 1)
        await resource.release()
        #expect(await resource.getCompletedCount() == 2)
    }
    
    @Test("패턴 A 무제한 fan-out: 20개 항목 capacity 4")
    func testPatternAUnlimitedFanOut20Items() async throws {
        let resource = try LimitedResource(capacity: 4)
        let gate = Gate()
        let items = Array(0..<20)
        
        async let results = processUnlimitedFanOut(items: items, resource: resource, gate: gate)
        
        let waitSuccess = await waitUntil {
            let accepted = await resource.getAcceptedCount()
            let rejected = await resource.getRejectedCount()
            return accepted + rejected == 20
        }
        #expect(waitSuccess, "모든 항목이 수락 또는 거절되어야 함")
        
        await gate.releaseAll()
        let outcomes = await results
        
        let doneCount = outcomes.filter { if case .done = $0 { return true }; return false }.count
        let rejectedCount = outcomes.filter { if case .rejected = $0 { return true }; return false }.count
        
        #expect(doneCount == 4, "수락된 항목은 4개")
        #expect(rejectedCount == 16, "거절된 항목은 16개")
        #expect(await resource.getMaxInFlight() == 4, "maxInFlight는 4")
        #expect(await resource.getInFlight() == 0, "완료 후 inFlight는 0")
        #expect(await resource.getAcceptedCount() == 4)
        #expect(await resource.getRejectedCount() == 16)
    }
    
    @Test("패턴 B 완료 순서 append: 역순 release로 순서 불일치")
    func testPatternBCompletionOrderReverse() async throws {
        let resource = try LimitedResource(capacity: 5)
        let gate = Gate()
        let recorder = CompletionRecorder()
        let items = [0, 1, 2, 3, 4]
        
        async let results = processCompletionOrder(items: items, resource: resource, gate: gate, recorder: recorder)
        
        let waitSuccess = await waitUntil {
            await resource.getAcceptedCount() == 5
        }
        #expect(waitSuccess, "모든 항목이 수락되어야 함")
        
        for index in items.reversed() {
            await gate.release(index: index)
            let _ = await waitUntil {
                await recorder.getCount() == 5 - index
            }
        }
        
        let resultArray = await results
        let expected = items.map { $0 * 2 }
        #expect(resultArray != expected, "역순 release 시 순서가 달라야 함")
        #expect(await resource.getMaxInFlight() <= 5)
        #expect(await resource.getRejectedCount() == 0)
    }
    
    @Test("패턴 C 청크 배치: 느린 항목이 배치 차단")
    func testPatternCChunkedBatchBlocking() async throws {
        let resource = try LimitedResource(capacity: 4)
        let gate = Gate()
        let items = Array(0..<8)
        
        async let results = processChunkedBatch(items: items, resource: resource, gate: gate)
        
        let waitSuccess1 = await waitUntil {
            await resource.getAcceptedCount() == 4
        }
        #expect(waitSuccess1, "첫 배치 4개가 시작되어야 함")
        
        await gate.release(index: 1)
        await gate.release(index: 2)
        await gate.release(index: 3)
        
        let waitSuccess2 = await waitUntil {
            await resource.getCompletedCount() == 3
        }
        #expect(waitSuccess2, "1,2,3이 완료되어야 함")
        
        #expect(await resource.getInFlight() == 1, "0번만 실행 중")
        
        for _ in 0..<1000 {
            await Task.yield()
        }
        
        #expect(await resource.getAcceptedCount() == 4, "4번이 시작되지 않음 (배치 차단)")
        
        await gate.releaseAll()
        let resultArray = await results
        
        let expected = items.map { $0 * 2 }
        #expect(resultArray == expected, "결과는 입력 순서")
        #expect(await resource.getMaxInFlight() <= 4)
        #expect(await resource.getRejectedCount() == 0)
    }
    
    @Test("패턴 D 슬라이딩 윈도: 느린 항목 있어도 다음 시작")
    func testPatternDSlidingWindowNonBlocking() async throws {
        let resource = try LimitedResource(capacity: 4)
        let gate = Gate()
        let items = Array(0..<8)
        
        async let results = processSlidingWindow(items: items, resource: resource, gate: gate)
        
        let waitSuccess1 = await waitUntil {
            await resource.getAcceptedCount() == 4
        }
        #expect(waitSuccess1, "첫 4개가 시작되어야 함")
        
        await gate.release(index: 1)
        await gate.release(index: 2)
        await gate.release(index: 3)
        
        let waitSuccess2 = await waitUntil {
            await resource.getCompletedCount() == 3
        }
        #expect(waitSuccess2, "1,2,3이 완료되어야 함")
        
        let waitSuccess3 = await waitUntil {
            await resource.getAcceptedCount() == 7
        }
        #expect(waitSuccess3, "4,5,6번이 시작되어야 함")
        #expect(await resource.getInFlight() == 4, "항상 4개 실행 중")
        
        await gate.releaseAll()
        let resultArray = await results
        
        let expected = items.map { $0 * 2 }
        #expect(resultArray == expected, "결과는 입력 순서")
        #expect(await resource.getMaxInFlight() <= 4)
        #expect(await resource.getRejectedCount() == 0)
    }
    
    @Test("빈 입력은 빈 결과 반환 패턴 A")
    func testEmptyInputPatternA() async throws {
        let resource = try LimitedResource(capacity: 4)
        let gate = Gate()
        let items: [Int] = []
        let results = await processUnlimitedFanOut(items: items, resource: resource, gate: gate)
        #expect(results.isEmpty)
        #expect(await resource.getAcceptedCount() == 0)
    }
    
    @Test("빈 입력은 빈 결과 반환 패턴 C")
    func testEmptyInputPatternC() async throws {
        let resource = try LimitedResource(capacity: 4)
        let gate = Gate()
        let items: [Int] = []
        let results = await processChunkedBatch(items: items, resource: resource, gate: gate)
        #expect(results.isEmpty)
        #expect(await resource.getAcceptedCount() == 0)
    }
    
    @Test("빈 입력은 빈 결과 반환 패턴 D")
    func testEmptyInputPatternD() async throws {
        let resource = try LimitedResource(capacity: 4)
        let gate = Gate()
        let items: [Int] = []
        let results = await processSlidingWindow(items: items, resource: resource, gate: gate)
        #expect(results.isEmpty)
        #expect(await resource.getAcceptedCount() == 0)
    }
    
    @Test("항목 수가 capacity보다 작을 때 패턴 C")
    func testItemsLessThanCapacityPatternC() async throws {
        let resource = try LimitedResource(capacity: 10)
        let gate = Gate()
        let items = [1, 2, 3]
        await gate.releaseAll()
        let results = await processChunkedBatch(items: items, resource: resource, gate: gate)
        let expected = items.map { $0 * 2 }
        #expect(results == expected)
        #expect(await resource.getMaxInFlight() <= 3)
    }
    
    @Test("항목 수가 capacity보다 작을 때 패턴 D")
    func testItemsLessThanCapacityPatternD() async throws {
        let resource = try LimitedResource(capacity: 10)
        let gate = Gate()
        let items = [1, 2, 3]
        await gate.releaseAll()
        let results = await processSlidingWindow(items: items, resource: resource, gate: gate)
        let expected = items.map { $0 * 2 }
        #expect(results == expected)
        #expect(await resource.getMaxInFlight() <= 3)
    }
    
    @Test("항목 수가 capacity와 같을 때 패턴 C")
    func testItemsEqualCapacityPatternC() async throws {
        let resource = try LimitedResource(capacity: 4)
        let gate = Gate()
        let items = [1, 2, 3, 4]
        await gate.releaseAll()
        let results = await processChunkedBatch(items: items, resource: resource, gate: gate)
        let expected = items.map { $0 * 2 }
        #expect(results == expected)
        #expect(await resource.getMaxInFlight() <= 4)
    }
    
    @Test("항목 수가 capacity와 같을 때 패턴 D")
    func testItemsEqualCapacityPatternD() async throws {
        let resource = try LimitedResource(capacity: 4)
        let gate = Gate()
        let items = [1, 2, 3, 4]
        await gate.releaseAll()
        let results = await processSlidingWindow(items: items, resource: resource, gate: gate)
        let expected = items.map { $0 * 2 }
        #expect(results == expected)
        #expect(await resource.getMaxInFlight() <= 4)
    }
    
    @Test("capacity 1 완전 직렬 패턴 C")
    func testCapacityOneSerialPatternC() async throws {
        let resource = try LimitedResource(capacity: 1)
        let gate = Gate()
        let items = [0, 1, 2, 3]
        await gate.releaseAll()
        let results = await processChunkedBatch(items: items, resource: resource, gate: gate)
        let expected = items.map { $0 * 2 }
        #expect(results == expected)
        #expect(await resource.getMaxInFlight() == 1)
        let startOrder = await resource.getStartOrder()
        #expect(startOrder == [0, 1, 2, 3])
    }
    
    @Test("capacity 1 완전 직렬 패턴 D")
    func testCapacityOneSerialPatternD() async throws {
        let resource = try LimitedResource(capacity: 1)
        let gate = Gate()
        let items = [0, 1, 2, 3]
        await gate.releaseAll()
        let results = await processSlidingWindow(items: items, resource: resource, gate: gate)
        let expected = items.map { $0 * 2 }
        #expect(results == expected)
        #expect(await resource.getMaxInFlight() == 1)
        let startOrder = await resource.getStartOrder()
        #expect(startOrder == [0, 1, 2, 3])
    }
    
    @Test("같은 값 중복 입력 패턴 C")
    func testDuplicateValuesPatternC() async throws {
        let resource = try LimitedResource(capacity: 3)
        let gate = Gate()
        let items = [5, 5, 5, 5, 5]
        await gate.releaseAll()
        let results = await processChunkedBatch(items: items, resource: resource, gate: gate)
        let expected = items.map { $0 * 2 }
        #expect(results == expected)
    }
    
    @Test("같은 값 중복 입력 패턴 D")
    func testDuplicateValuesPatternD() async throws {
        let resource = try LimitedResource(capacity: 3)
        let gate = Gate()
        let items = [5, 5, 5, 5, 5]
        await gate.releaseAll()
        let results = await processSlidingWindow(items: items, resource: resource, gate: gate)
        let expected = items.map { $0 * 2 }
        #expect(results == expected)
    }
    
    @Test("Gate releasedAll 플래그 동작")
    func testGateReleasedAllFlag() async {
        let gate = Gate()
        await gate.releaseAll()
        await gate.waitFor(index: 0)
        await gate.waitFor(index: 1)
        #expect(Bool(true))
    }
    
    @Test("CompletionRecorder 기록")
    func testCompletionRecorder() async {
        let recorder = CompletionRecorder()
        await recorder.record(index: 0, value: 10)
        await recorder.record(index: 1, value: 20)
        #expect(await recorder.getCount() == 2)
        let completions = await recorder.getCompletions()
        #expect(completions.count == 2)
        #expect(completions[0].0 == 0)
        #expect(completions[0].1 == 10)
        #expect(completions[1].0 == 1)
        #expect(completions[1].1 == 20)
    }
    
    @Test("waitUntil 성공")
    func testWaitUntilSuccess() async {
        actor Counter {
            var value = 0
            func increment() -> Int {
                value += 1
                return value
            }
        }
        let counter = Counter()
        let success = await waitUntil(maxYields: 10) {
            await counter.increment() >= 3
        }
        #expect(success == true)
    }
    
    @Test("waitUntil 실패")
    func testWaitUntilFailure() async {
        let success = await waitUntil(maxYields: 10) {
            return false
        }
        #expect(success == false)
    }
    
    @Test("LimitedResource 시작 순서 기록")
    func testStartOrderRecording() async throws {
        let resource = try LimitedResource(capacity: 10)
        try await resource.acquire(index: 5)
        try await resource.acquire(index: 3)
        try await resource.acquire(index: 1)
        let startOrder = await resource.getStartOrder()
        #expect(startOrder == [5, 3, 1])
    }
    
    @Test("LimitedResource capacity 초과 시 거절")
    func testResourceCapacityExceeded() async throws {
        let resource = try LimitedResource(capacity: 2)
        try await resource.acquire(index: 0)
        try await resource.acquire(index: 1)
        do {
            try await resource.acquire(index: 2)
            Issue.record("capacity 초과는 거절되어야 함")
        } catch let error as ResourceError {
            #expect(error == ResourceError.capacityExceeded)
        }
    }
    
    @Test("패턴 C 순서 보존")
    func testPatternCOrderPreserved() async throws {
        let resource = try LimitedResource(capacity: 10)
        let gate = Gate()
        let items = [5, 3, 8, 1]
        await gate.releaseAll()
        let results = await processChunkedBatch(items: items, resource: resource, gate: gate)
        #expect(results == [10, 6, 16, 2])
    }
    
    @Test("패턴 D 순서 보존")
    func testPatternDOrderPreserved() async throws {
        let resource = try LimitedResource(capacity: 10)
        let gate = Gate()
        let items = [5, 3, 8, 1]
        await gate.releaseAll()
        let results = await processSlidingWindow(items: items, resource: resource, gate: gate)
        #expect(results == [10, 6, 16, 2])
    }
}
