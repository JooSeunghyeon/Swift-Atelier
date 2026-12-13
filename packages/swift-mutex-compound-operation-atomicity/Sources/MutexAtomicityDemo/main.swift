#if canImport(Glibc)
import Glibc
#elseif canImport(Darwin)
import Darwin
#endif
import MutexAtomicity

enum DemoProbeError: Error {
    case intentional
}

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
struct MutexAtomicityDemo {
    static func main() async {
        print("=== Swift Mutex 복합 연산 원자성 설계 비교 ===\n")
        var checker = CheckRunner()

        print("## 1. 결정적 교차 재현 (SplitWallet)")
        let split = SplitWallet(initialBalance: 100)
        let observedA = split.readBalance()
        let observedB = split.readBalance()
        let resultA = split.commitWithdraw(observed: observedA, amount: 80)
        let resultB = split.commitWithdraw(observed: observedB, amount: 80)
        let finalSplit = split.currentBalance()
        checker.verify(observedA == 100 && observedB == 100, "교차 읽기 관찰값 둘 다 100")
        checker.verify({
            if case .ok(let remaining) = resultA { return remaining == 20 }
            return false
        }(), "교차 A 쓰기 결과 ok(remaining: 20)")
        checker.verify({
            if case .ok(let remaining) = resultB { return remaining == 20 }
            return false
        }(), "교차 B 쓰기 결과 ok(remaining: 20)")
        checker.verify(finalSplit == 20, "교차 최종 잔액 20 (유실: 성공 2회인데 차감은 80)")

        print("\n## 2. AtomicWallet 동일 시나리오 (순차)")
        let atomicSequential = AtomicWallet(initialBalance: 100)
        let atomicFirst = atomicSequential.withdraw(amount: 80)
        let atomicSecond = atomicSequential.withdraw(amount: 80)
        checker.verify({
            if case .ok(let remaining) = atomicFirst { return remaining == 20 }
            return false
        }(), "원자 첫 인출 ok(remaining: 20)")
        checker.verify({
            if case .insufficient(let balance) = atomicSecond { return balance == 20 }
            return false
        }(), "원자 둘째 인출 insufficient(balance: 20)")
        checker.verify(atomicSequential.currentBalance() == 20, "원자 최종 잔액 20")

        print("\n## 3. 동시 실행 (비결정 수치는 부등식 판정만 출력)")
        let splitStats = await runConcurrentSplitWithdrawals(
            initialBalance: 1000,
            amount: 1,
            taskCount: 2000
        )
        let atomicStats = await runConcurrentAtomicWithdrawals(
            initialBalance: 1000,
            amount: 1,
            taskCount: 2000
        )
        checker.verify(
            splitStats.successCount >= 1000 && splitStats.finalBalance == 0,
            "분리 버전: successCount >= 1000 이고 finalBalance == 0 (실제 successCount는 실행마다 다름)"
        )
        checker.verify(
            atomicStats.successCount == 1000 && atomicStats.finalBalance == 0,
            "원자 버전: successCount == 1000 이고 finalBalance == 0"
        )

        print("\n## 4. withLock 안 throw 후 값 유지 (NaiveStore)")
        let naive = NaiveStore(initialState: [1, 2, 3])
        do {
            try naive.mutate { (items: inout [Int]) in
                items.append(4)
                throw DemoProbeError.intentional
            }
            checker.verify(false, "NaiveStore는 throw 해야 함")
        } catch DemoProbeError.intentional {
            checker.verify(naive.snapshot() == [1, 2, 3, 4], "NaiveStore throw 후에도 [1, 2, 3, 4]")
        } catch {
            checker.verify(false, "NaiveStore 예상치 못한 에러")
        }

        print("\n## 5. 트랜잭션 롤백 (TransactionalStore)")
        let transactional = TransactionalStore(initialState: [1, 2, 3])
        do {
            try transactional.transaction { (items: inout [Int]) in
                items.append(4)
                throw DemoProbeError.intentional
            }
            checker.verify(false, "TransactionalStore는 throw 해야 함")
        } catch DemoProbeError.intentional {
            checker.verify(transactional.snapshot() == [1, 2, 3], "TransactionalStore throw 시 원본 [1, 2, 3] 유지")
        } catch {
            checker.verify(false, "TransactionalStore 예상치 못한 에러")
        }
        let committed = transactional.transaction { (items: inout [Int]) -> Int in
            items.append(9)
            return items.count
        }
        checker.verify(committed == 4 && transactional.snapshot() == [1, 2, 3, 9], "TransactionalStore 성공 시 커밋")

        print("\n## 6. 중첩 잠금 시도 (withLockIfAvailable)")
        let probe = NestedLockProbe(initialValue: 42)
        let outside = probe.tryWithLockIfAvailable { (value: inout Int) in
            value
        }
        checker.verify({
            if case .value(let v) = outside { return v == 42 }
            return false
        }(), "잠금 밖 withLockIfAvailable는 value(42)")
        let nested = probe.probeReentryWhileHoldingLock()
        checker.verify({
            if case .busy = nested { return true }
            return false
        }(), "잠금 중 재진입 withLockIfAvailable는 busy")
        print("참고: 같은 Mutex에 withLock을 중첩하면 교착이므로 실행하지 않는다.")

        print("\n## 7. 경계 케이스")
        let boundary = AtomicWallet(initialBalance: 50)
        checker.verify({
            if case .invalidAmount = boundary.withdraw(amount: 0) { return true }
            return false
        }(), "금액 0은 invalidAmount")
        checker.verify({
            if case .invalidAmount = boundary.withdraw(amount: -1) { return true }
            return false
        }(), "음수 금액은 invalidAmount")
        checker.verify({
            if case .ok(let remaining) = boundary.withdraw(amount: 50) { return remaining == 0 }
            return false
        }(), "잔액과 같은 금액은 ok(remaining: 0)")
        checker.verify({
            if case .insufficient(let balance) = boundary.withdraw(amount: 1) { return balance == 0 }
            return false
        }(), "잔액 0에서 인출은 insufficient")
        let almost = AtomicWallet(initialBalance: 10)
        checker.verify({
            if case .insufficient(let balance) = almost.withdraw(amount: 11) { return balance == 10 }
            return false
        }(), "잔액보다 1 큰 금액은 insufficient")

        print("")
        if checker.allPassed {
            print("ALL_CHECKS_PASSED")
        } else {
            print("SOME_CHECKS_FAILED")
            exit(1)
        }
    }
}
