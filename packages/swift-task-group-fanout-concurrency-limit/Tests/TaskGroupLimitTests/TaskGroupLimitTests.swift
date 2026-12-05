import Testing
import Foundation
@testable import TaskGroupLimit

@Suite("TaskGroup 동시 실행 한도 및 순서 테스트")
struct TaskGroupLimitTests {
    
    @Test("Gate는 이미 release된 인덱스는 즉시 통과")
    func testGateReleasedIndexPassesImmediately() async {
        let gate = Gate()
        await gate.release(index: 0)
        await gate.waitFor(index: 0)
        #expect(Bool(true))
    }
    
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
    
    @Test("LimitedResource maxInFlight 추적")
    func testMaxInFlightTracking() async throws {
        let resource = try LimitedResource(capacity: 5)
        try await resource.acquire(index: 0)
        try await resource.acquire(index: 1)
        try await resource.acquire(index: 2)
        let maxInFlight1 = await resource.getMaxInFlight()
        #expect(maxInFlight1 == 3)
        await resource.release()
        try await resource.acquire(index: 3)
        let maxInFlight2 = await resource.getMaxInFlight()
        #expect(maxInFlight2 == 3)
    }
    
    @Test("LimitedResource 거절 카운트")
    func testRejectedCount() async throws {
        let resource = try LimitedResource(capacity: 2)
        try await resource.acquire(index: 0)
        try await resource.acquire(index: 1)
        let rejected1 = await resource.getRejectedCount()
        #expect(rejected1 == 0)
        do {
            try await resource.acquire(index: 2)
        } catch {}
        do {
            try await resource.acquire(index: 3)
        } catch {}
        let rejected2 = await resource.getRejectedCount()
        #expect(rejected2 == 2)
    }
    
    @Test("LimitedResource 수락 카운트")
    func testAcceptedCount() async throws {
        let resource = try LimitedResource(capacity: 2)
        let accepted1 = await resource.getAcceptedCount()
        #expect(accepted1 == 0)
        try await resource.acquire(index: 0)
        try await resource.acquire(index: 1)
        let accepted2 = await resource.getAcceptedCount()
        #expect(accepted2 == 2)
    }
    
    @Test("Gate 여러 인덱스")
    func testGateMultipleIndices() async {
        let gate = Gate()
        await gate.release(index: 0)
        await gate.release(index: 2)
        await gate.waitFor(index: 0)
        await gate.waitFor(index: 2)
        #expect(Bool(true))
    }
    
    @Test("LimitedResource capacity는 양수여야 함")
    func testLimitedResourceCapacityMustBePositive() async throws {
        let resource = try LimitedResource(capacity: 5)
        let capacity = await resource.capacity
        #expect(capacity == 5)
    }
    
    @Test("빈 입력 패턴 C")
    func testEmptyInputPatternC() async throws {
        let resource = try LimitedResource(capacity: 4)
        let gate = Gate()
        let items: [Int] = []
        let results = await processChunkedBatch(items: items, resource: resource, gate: gate)
        #expect(results.isEmpty)
    }
    
    @Test("빈 입력 패턴 D")
    func testEmptyInputPatternD() async throws {
        let resource = try LimitedResource(capacity: 4)
        let gate = Gate()
        let items: [Int] = []
        let results = await processSlidingWindow(items: items, resource: resource, gate: gate)
        #expect(results.isEmpty)
    }
}
