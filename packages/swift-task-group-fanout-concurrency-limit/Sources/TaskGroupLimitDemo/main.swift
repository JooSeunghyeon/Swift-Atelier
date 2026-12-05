import Foundation
import TaskGroupLimit

@main
struct TaskGroupLimitDemo {
    static func main() async {
        print("=== Swift TaskGroup 동시 실행 한도 및 순서 복원 설계 비교 ===\n")
        
        print("1. LimitedResource capacity 검증")
        do {
            _ = try LimitedResource(capacity: 0)
            print("검증 실패: capacity 0은 거부되어야 함")
            exit(1)
        } catch {
            print("capacity 0: 거부됨 (\(error))")
        }
        do {
            _ = try LimitedResource(capacity: -1)
            print("검증 실패: capacity 음수는 거부되어야 함")
            exit(1)
        } catch {
            print("capacity -1: 거부됨 (\(error))")
        }
        _ = try! LimitedResource(capacity: 4)
        print("capacity 4: 허용됨\n")
        
        print("2. LimitedResource 동시 실행 한도 추적")
        let resource = try! LimitedResource(capacity: 3)
        try! await resource.acquire(index: 0)
        try! await resource.acquire(index: 1)
        try! await resource.acquire(index: 2)
        print("3개 항목 획득 완료")
        print("현재 inFlight: \(await resource.getInFlight())")
        print("maxInFlight: \(await resource.getMaxInFlight())")
        do {
            try await resource.acquire(index: 3)
            print("검증 실패: capacity 초과는 거절되어야 함")
            exit(1)
        } catch {
            print("4번째 항목 거절됨 (\(error))")
        }
        print("거절 횟수: \(await resource.getRejectedCount())")
        await resource.release()
        print("1개 해제 후 inFlight: \(await resource.getInFlight())")
        try! await resource.acquire(index: 3)
        print("4번째 항목 획득 완료\n")
        
        print("3. Gate 결정적 완료 제어")
        let gate = Gate()
        print("인덱스 0, 2 release")
        await gate.release(index: 0)
        await gate.release(index: 2)
        await gate.waitFor(index: 0)
        print("인덱스 0 대기 완료 (즉시)")
        await gate.waitFor(index: 2)
        print("인덱스 2 대기 완료 (즉시)\n")
        
        print("4. 패턴 C - 청크 배치 (경계 케이스)")
        let resourceC = try! LimitedResource(capacity: 2)
        let gateC = Gate()
        await gateC.releaseAll()
        let itemsC: [Int] = []
        let resultsC = await processChunkedBatch(items: itemsC, resource: resourceC, gate: gateC)
        print("빈 입력 결과: \(resultsC)")
        if resultsC.isEmpty {
            print("검증 통과: 빈 입력은 빈 결과 반환\n")
        } else {
            print("검증 실패")
            exit(1)
        }
        
        print("5. 패턴 D - 슬라이딩 윈도 (경계 케이스)")
        let resourceD = try! LimitedResource(capacity: 2)
        let gateD = Gate()
        await gateD.releaseAll()
        let itemsD: [Int] = []
        let resultsD = await processSlidingWindow(items: itemsD, resource: resourceD, gate: gateD)
        print("빈 입력 결과: \(resultsD)")
        if resultsD.isEmpty {
            print("검증 통과: 빈 입력은 빈 결과 반환\n")
        } else {
            print("검증 실패")
            exit(1)
        }
        
        print("6. 직렬 TaskGroup 동작 확인")
        let simpleResult = await withTaskGroup(of: (Int, Int).self) { group in
            for (index, value) in [10, 20, 30].enumerated() {
                group.addTask {
                    return (index, value * 2)
                }
            }
            var results: [(Int, Int)] = []
            for await result in group {
                results.append(result)
            }
            results.sort { $0.0 < $1.0 }
            return results.map { $0.1 }
        }
        print("TaskGroup 결과: \(simpleResult)")
        if simpleResult == [20, 40, 60] {
            print("검증 통과: 인덱스 태그로 순서 복원\n")
        } else {
            print("검증 실패")
            exit(1)
        }
        
        print("7. capacity 1 직렬 실행")
        let serialResource = try! LimitedResource(capacity: 1)
        try! await serialResource.acquire(index: 0)
        await serialResource.release()
        try! await serialResource.acquire(index: 1)
        await serialResource.release()
        try! await serialResource.acquire(index: 2)
        await serialResource.release()
        let startOrder = await serialResource.getStartOrder()
        let maxInFlight = await serialResource.getMaxInFlight()
        print("시작 순서: \(startOrder)")
        print("maxInFlight: \(maxInFlight)")
        if startOrder == [0, 1, 2] && maxInFlight == 1 {
            print("검증 통과: capacity 1은 완전 직렬\n")
        } else {
            print("검증 실패")
            exit(1)
        }
        
        print("ALL_CHECKS_PASSED")
    }
}
