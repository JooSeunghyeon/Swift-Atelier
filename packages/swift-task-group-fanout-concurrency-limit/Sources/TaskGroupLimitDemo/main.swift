import Foundation
import TaskGroupLimit

func verifyCondition(_ condition: Bool, message: String) {
    if !condition {
        print("검증 실패: \(message)")
        exit(1)
    }
}

@main
struct TaskGroupLimitDemo {
    static func main() async {
        print("=== Swift TaskGroup 동시 실행 한도 및 순서 복원 설계 비교 ===\n")
        
        print("## 패턴 A - 무제한 fan-out (실패 설계)")
        print("20개 항목, capacity 4\n")
        
        let resourceA = try! LimitedResource(capacity: 4)
        let gateA = Gate()
        let itemsA = Array(0..<20)
        
        async let resultsA = processUnlimitedFanOut(items: itemsA, resource: resourceA, gate: gateA)
        
        let waitSuccessA = await waitUntil {
            let accepted = await resourceA.getAcceptedCount()
            let rejected = await resourceA.getRejectedCount()
            return accepted + rejected == 20
        }
        verifyCondition(waitSuccessA, message: "패턴 A: 모든 항목이 수락 또는 거절되어야 함")
        
        await gateA.releaseAll()
        let outcomesA = await resultsA
        
        let doneCountA = outcomesA.filter { if case .done = $0 { return true }; return false }.count
        let rejectedCountA = outcomesA.filter { if case .rejected = $0 { return true }; return false }.count
        let maxInFlightA = await resourceA.getMaxInFlight()
        let inFlightAfterA = await resourceA.getInFlight()
        
        print("| 항목 | 값 |")
        print("|------|------|")
        print("| 항목 수 | 20 |")
        print("| capacity | 4 |")
        print("| 수락 수 | \(doneCountA) |")
        print("| 거절 수 | \(rejectedCountA) |")
        print("| maxInFlight | \(maxInFlightA) |")
        print("| 완료 후 inFlight | \(inFlightAfterA) |")
        
        verifyCondition(doneCountA == 4, message: "패턴 A: 수락 4개")
        verifyCondition(rejectedCountA == 16, message: "패턴 A: 거절 16개")
        verifyCondition(maxInFlightA == 4, message: "패턴 A: maxInFlight 4")
        verifyCondition(inFlightAfterA == 0, message: "패턴 A: 완료 후 inFlight 0")
        
        print("\n문제: 모든 항목을 한 번에 addTask하면 capacity 초과 항목이 거절된다.\n")
        
        print("## 패턴 B - 완료 순서 append (실패 설계)")
        print("5개 항목, capacity 5, 역순 release\n")
        
        let resourceB = try! LimitedResource(capacity: 5)
        let gateB = Gate()
        let recorderB = CompletionRecorder()
        let itemsB = [0, 1, 2, 3, 4]
        
        async let resultsB = processCompletionOrder(items: itemsB, resource: resourceB, gate: gateB, recorder: recorderB)
        
        let waitSuccessB = await waitUntil {
            await resourceB.getAcceptedCount() == 5
        }
        verifyCondition(waitSuccessB, message: "패턴 B: 모든 항목이 수락되어야 함")
        
        for index in itemsB.reversed() {
            await gateB.release(index: index)
            let _ = await waitUntil {
                await recorderB.getCount() == 5 - index
            }
        }
        
        let resultArrayB = await resultsB
        let expectedB = itemsB.map { $0 * 2 }
        let maxInFlightB = await resourceB.getMaxInFlight()
        let rejectedCountB = await resourceB.getRejectedCount()
        
        print("| 항목 | 값 |")
        print("|------|------|")
        print("| 항목 | \(itemsB) |")
        print("| release 순서 | 역순 [4, 3, 2, 1, 0] |")
        print("| 기대 결과 | \(expectedB) |")
        print("| 실제 결과 | \(resultArrayB) |")
        print("| 순서 일치 | \(resultArrayB == expectedB) |")
        print("| maxInFlight | \(maxInFlightB) |")
        print("| 거절 수 | \(rejectedCountB) |")
        
        verifyCondition(resultArrayB != expectedB, message: "패턴 B: 역순 release 시 순서가 달라야 함")
        verifyCondition(rejectedCountB == 0, message: "패턴 B: 거절 0개")
        
        print("\n문제: for await로 받아 append하면 완료 순서에 의존하여 입력 순서가 보존되지 않는다.\n")
        
        print("## 패턴 C - 청크 배치 (한도 준수, 배치 차단)")
        print("8개 항목, capacity 4\n")
        
        let resourceC = try! LimitedResource(capacity: 4)
        let gateC = Gate()
        let itemsC = Array(0..<8)
        
        async let resultsC = processChunkedBatch(items: itemsC, resource: resourceC, gate: gateC)
        
        let waitSuccessC1 = await waitUntil {
            await resourceC.getAcceptedCount() == 4
        }
        verifyCondition(waitSuccessC1, message: "패턴 C: 첫 배치 4개 시작")
        
        await gateC.release(index: 1)
        await gateC.release(index: 2)
        await gateC.release(index: 3)
        
        let waitSuccessC2 = await waitUntil {
            await resourceC.getCompletedCount() == 3
        }
        verifyCondition(waitSuccessC2, message: "패턴 C: 1,2,3 완료")
        
        let inFlightC = await resourceC.getInFlight()
        
        for _ in 0..<1000 {
            await Task.yield()
        }
        
        let acceptedCountC = await resourceC.getAcceptedCount()
        
        await gateC.releaseAll()
        let resultArrayC = await resultsC
        
        let expectedC = itemsC.map { $0 * 2 }
        let maxInFlightC = await resourceC.getMaxInFlight()
        let rejectedCountC = await resourceC.getRejectedCount()
        
        print("| 항목 | 값 |")
        print("|------|------|")
        print("| 항목 수 | 8 |")
        print("| capacity | 4 |")
        print("| 0번만 미완료 상태 inFlight | \(inFlightC) |")
        print("| 0번만 미완료 상태 acceptedCount | \(acceptedCountC) |")
        print("| maxInFlight | \(maxInFlightC) |")
        print("| 거절 수 | \(rejectedCountC) |")
        print("| 결과 순서 일치 | \(resultArrayC == expectedC) |")
        
        verifyCondition(inFlightC == 1, message: "패턴 C: 0번만 실행 중")
        verifyCondition(acceptedCountC == 4, message: "패턴 C: 4번 미시작 (배치 차단)")
        verifyCondition(maxInFlightC <= 4, message: "패턴 C: maxInFlight ≤ 4")
        verifyCondition(rejectedCountC == 0, message: "패턴 C: 거절 0개")
        verifyCondition(resultArrayC == expectedC, message: "패턴 C: 순서 일치")
        
        print("\n단점: 배치 전체가 완료되어야 다음 배치가 시작된다.\n")
        
        print("## 패턴 D - 슬라이딩 윈도 + 인덱스 태그 (최적 설계)")
        print("8개 항목, capacity 4\n")
        
        let resourceD = try! LimitedResource(capacity: 4)
        let gateD = Gate()
        let itemsD = Array(0..<8)
        
        async let resultsD = processSlidingWindow(items: itemsD, resource: resourceD, gate: gateD)
        
        let waitSuccessD1 = await waitUntil {
            await resourceD.getAcceptedCount() == 4
        }
        verifyCondition(waitSuccessD1, message: "패턴 D: 첫 4개 시작")
        
        await gateD.release(index: 1)
        await gateD.release(index: 2)
        await gateD.release(index: 3)
        
        let waitSuccessD2 = await waitUntil {
            await resourceD.getCompletedCount() == 3
        }
        verifyCondition(waitSuccessD2, message: "패턴 D: 1,2,3 완료")
        
        let waitSuccessD3 = await waitUntil {
            await resourceD.getAcceptedCount() == 7
        }
        verifyCondition(waitSuccessD3, message: "패턴 D: 4,5,6 시작")
        
        let inFlightD = await resourceD.getInFlight()
        let acceptedCountD = await resourceD.getAcceptedCount()
        
        await gateD.releaseAll()
        let resultArrayD = await resultsD
        
        let expectedD = itemsD.map { $0 * 2 }
        let maxInFlightD = await resourceD.getMaxInFlight()
        let rejectedCountD = await resourceD.getRejectedCount()
        
        print("| 항목 | 값 |")
        print("|------|------|")
        print("| 항목 수 | 8 |")
        print("| capacity | 4 |")
        print("| 0번만 미완료 상태 inFlight | \(inFlightD) |")
        print("| 0번만 미완료 상태 acceptedCount | \(acceptedCountD) |")
        print("| maxInFlight | \(maxInFlightD) |")
        print("| 거절 수 | \(rejectedCountD) |")
        print("| 결과 순서 일치 | \(resultArrayD == expectedD) |")
        
        verifyCondition(inFlightD == 4, message: "패턴 D: 항상 4개 실행 중")
        verifyCondition(acceptedCountD == 7, message: "패턴 D: 4,5,6 시작됨 (슬라이딩 윈도)")
        verifyCondition(maxInFlightD <= 4, message: "패턴 D: maxInFlight ≤ 4")
        verifyCondition(rejectedCountD == 0, message: "패턴 D: 거절 0개")
        verifyCondition(resultArrayD == expectedD, message: "패턴 D: 순서 일치")
        
        print("\n장점: 슬라이딩 윈도로 한도를 지키고, 인덱스 태그로 순서를 복원한다.\n")
        
        print("## 경계 케이스")
        print("\n### 빈 입력")
        let resourceEmpty = try! LimitedResource(capacity: 4)
        let gateEmpty = Gate()
        let resultsEmpty = await processSlidingWindow(items: [], resource: resourceEmpty, gate: gateEmpty)
        verifyCondition(resultsEmpty.isEmpty, message: "빈 입력은 빈 결과")
        verifyCondition(await resourceEmpty.getAcceptedCount() == 0, message: "빈 입력은 자원 접근 0")
        print("✓ 빈 입력 검증 통과")
        
        print("\n### capacity 1 (완전 직렬)")
        let resourceSerial = try! LimitedResource(capacity: 1)
        let gateSerial = Gate()
        await gateSerial.releaseAll()
        let resultsSerial = await processSlidingWindow(items: [0, 1, 2], resource: resourceSerial, gate: gateSerial)
        verifyCondition(resultsSerial == [0, 2, 4], message: "capacity 1 순서 일치")
        verifyCondition(await resourceSerial.getMaxInFlight() == 1, message: "capacity 1 maxInFlight")
        let startOrderSerial = await resourceSerial.getStartOrder()
        verifyCondition(startOrderSerial == [0, 1, 2], message: "capacity 1 시작 순서")
        print("✓ capacity 1 검증 통과")
        
        print("\n### capacity 0 거부")
        do {
            _ = try LimitedResource(capacity: 0)
            print("검증 실패: capacity 0은 거부되어야 함")
            exit(1)
        } catch {
            print("✓ capacity 0 거부됨")
        }
        
        print("\n### capacity 음수 거부")
        do {
            _ = try LimitedResource(capacity: -1)
            print("검증 실패: capacity 음수는 거부되어야 함")
            exit(1)
        } catch {
            print("✓ capacity 음수 거부됨")
        }
        
        print("\nALL_CHECKS_PASSED")
    }
}
