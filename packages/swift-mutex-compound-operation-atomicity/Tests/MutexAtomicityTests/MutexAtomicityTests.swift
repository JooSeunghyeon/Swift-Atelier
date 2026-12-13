import Testing
@testable import MutexAtomicity

enum TestProbeError: Error {
    case intentional
}

@Suite("Mutex 복합 연산 원자성 테스트")
struct MutexAtomicityTests {

    @Test("SplitWallet 결정적 교차: 성공 2회처럼 보이지만 잔액 20")
    func testSplitWalletDeterministicInterleaveLosesUpdate() {
        let wallet = SplitWallet(initialBalance: 100)
        let observedA = wallet.readBalance()
        let observedB = wallet.readBalance()
        #expect(observedA == 100)
        #expect(observedB == 100)
        let resultA = wallet.commitWithdraw(observed: observedA, amount: 80)
        let resultB = wallet.commitWithdraw(observed: observedB, amount: 80)
        #expect(resultA == .ok(remaining: 20))
        #expect(resultB == .ok(remaining: 20))
        #expect(wallet.currentBalance() == 20)
    }

    @Test("SplitWallet withdraw도 읽기·쓰기 분리 경로를 탄다")
    func testSplitWalletWithdrawUsesSplitPath() {
        let wallet = SplitWallet(initialBalance: 40)
        #expect(wallet.withdraw(amount: 10) == .ok(remaining: 30))
        #expect(wallet.currentBalance() == 30)
    }

    @Test("AtomicWallet 순차 인출은 둘째를 거절한다")
    func testAtomicWalletSequentialRejectsSecond() {
        let wallet = AtomicWallet(initialBalance: 100)
        #expect(wallet.withdraw(amount: 80) == .ok(remaining: 20))
        #expect(wallet.withdraw(amount: 80) == .insufficient(balance: 20))
        #expect(wallet.currentBalance() == 20)
    }

    @Test("AtomicWallet 동시 인출은 성공 횟수와 잔액이 일치한다")
    func testAtomicWalletConcurrentSuccessEqualsCapacity() async {
        let stats = await runConcurrentAtomicWithdrawals(
            initialBalance: 1000,
            amount: 1,
            taskCount: 2000
        )
        #expect(stats.successCount == 1000)
        #expect(stats.finalBalance == 0)
    }

    @Test("AtomicWallet 동시 인출을 두 번 더 돌려도 동일하다")
    func testAtomicWalletConcurrentIsStableAcrossRuns() async {
        for _ in 0..<2 {
            let stats = await runConcurrentAtomicWithdrawals(
                initialBalance: 500,
                amount: 1,
                taskCount: 800
            )
            #expect(stats.successCount == 500)
            #expect(stats.finalBalance == 0)
        }
    }

    @Test("SplitWallet 동시 인출은 성공 횟수가 가능 횟수 이상일 수 있다")
    func testSplitWalletConcurrentMayOverWithdraw() async {
        let stats = await runConcurrentSplitWithdrawals(
            initialBalance: 1000,
            amount: 1,
            taskCount: 2000
        )
        #expect(stats.successCount >= 1000)
        #expect(stats.finalBalance == 0)
    }

    @Test("NaiveStore는 throw 전 변경을 유지한다")
    func testNaiveStoreKeepsMutationAfterThrow() {
        let store = NaiveStore(initialState: [1, 2, 3])
        do {
            try store.mutate { (items: inout [Int]) in
                items.append(4)
                throw TestProbeError.intentional
            }
            Issue.record("throw가 나와야 함")
        } catch TestProbeError.intentional {
            #expect(store.snapshot() == [1, 2, 3, 4])
        } catch {
            Issue.record("예상치 못한 에러")
        }
    }

    @Test("TransactionalStore는 throw 시 원본을 유지한다")
    func testTransactionalStoreRollsBackOnThrow() {
        let store = TransactionalStore(initialState: [1, 2, 3])
        do {
            try store.transaction { (items: inout [Int]) in
                items.append(4)
                throw TestProbeError.intentional
            }
            Issue.record("throw가 나와야 함")
        } catch TestProbeError.intentional {
            #expect(store.snapshot() == [1, 2, 3])
        } catch {
            Issue.record("예상치 못한 에러")
        }
    }

    @Test("TransactionalStore는 성공 시 커밋한다")
    func testTransactionalStoreCommitsOnSuccess() {
        let store = TransactionalStore(initialState: [1, 2, 3])
        let count = store.transaction { (items: inout [Int]) -> Int in
            items.append(9)
            return items.count
        }
        #expect(count == 4)
        #expect(store.snapshot() == [1, 2, 3, 9])
    }

    @Test("TransactionalStore 중첩 변경도 성공 시에만 반영된다")
    func testTransactionalStoreMultipleMutationsCommitTogether() {
        let store = TransactionalStore(initialState: ["a"])
        store.transaction { (items: inout [String]) in
            items.append("b")
            items.append("c")
        }
        #expect(store.snapshot() == ["a", "b", "c"])
    }

    @Test("잠금 밖 withLockIfAvailable는 값을 반환한다")
    func testNestedLockOutsideReturnsValue() {
        let probe = NestedLockProbe(initialValue: 7)
        let attempt = probe.tryWithLockIfAvailable { (value: inout Int) in
            value * 2
        }
        #expect(attempt == .value(14))
        #expect(probe.read() == 7)
    }

    @Test("잠금 중 withLockIfAvailable 재진입은 busy다")
    func testNestedLockReentryReturnsBusy() {
        let probe = NestedLockProbe(initialValue: 42)
        let attempt = probe.probeReentryWhileHoldingLock()
        #expect(attempt == .busy)
        #expect(probe.read() == 42)
    }

    @Test("tryWithLockIfAvailable로 값을 갱신할 수 있다")
    func testTryWithLockIfAvailableMutatesWhenFree() {
        let probe = NestedLockProbe(initialValue: 1)
        let attempt = probe.tryWithLockIfAvailable { (value: inout Int) in
            value += 4
            return value
        }
        #expect(attempt == .value(5))
        #expect(probe.read() == 5)
    }

    @Test("AtomicWallet 금액 0은 invalidAmount")
    func testAtomicWalletRejectsZeroAmount() {
        let wallet = AtomicWallet(initialBalance: 10)
        #expect(wallet.withdraw(amount: 0) == .invalidAmount)
        #expect(wallet.currentBalance() == 10)
    }

    @Test("AtomicWallet 음수 금액은 invalidAmount")
    func testAtomicWalletRejectsNegativeAmount() {
        let wallet = AtomicWallet(initialBalance: 10)
        #expect(wallet.withdraw(amount: -5) == .invalidAmount)
        #expect(wallet.currentBalance() == 10)
    }

    @Test("SplitWallet 금액 0·음수는 invalidAmount")
    func testSplitWalletRejectsNonPositiveAmount() {
        let wallet = SplitWallet(initialBalance: 10)
        #expect(wallet.withdraw(amount: 0) == .invalidAmount)
        #expect(wallet.withdraw(amount: -3) == .invalidAmount)
        #expect(wallet.currentBalance() == 10)
    }

    @Test("AtomicWallet 잔액과 같은 금액은 성공 후 0")
    func testAtomicWalletExactBalanceSucceedsToZero() {
        let wallet = AtomicWallet(initialBalance: 25)
        #expect(wallet.withdraw(amount: 25) == .ok(remaining: 0))
        #expect(wallet.currentBalance() == 0)
    }

    @Test("AtomicWallet 잔액보다 1 큰 금액은 insufficient")
    func testAtomicWalletAmountOneAboveBalanceIsInsufficient() {
        let wallet = AtomicWallet(initialBalance: 10)
        #expect(wallet.withdraw(amount: 11) == .insufficient(balance: 10))
        #expect(wallet.currentBalance() == 10)
    }

    @Test("AtomicWallet 잔액 0에서 인출은 insufficient")
    func testAtomicWalletZeroBalanceWithdrawIsInsufficient() {
        let wallet = AtomicWallet(initialBalance: 0)
        #expect(wallet.withdraw(amount: 1) == .insufficient(balance: 0))
        #expect(wallet.currentBalance() == 0)
    }

    @Test("SplitWallet 잔액 부족은 insufficient")
    func testSplitWalletInsufficientBalance() {
        let wallet = SplitWallet(initialBalance: 5)
        #expect(wallet.withdraw(amount: 6) == .insufficient(balance: 5))
        #expect(wallet.currentBalance() == 5)
    }

    @Test("SplitWallet commitWithdraw도 비양수·부족을 거절한다")
    func testSplitWalletCommitWithdrawRejectsInvalidAndInsufficient() {
        let wallet = SplitWallet(initialBalance: 8)
        #expect(wallet.commitWithdraw(observed: 8, amount: 0) == .invalidAmount)
        #expect(wallet.commitWithdraw(observed: 8, amount: -1) == .invalidAmount)
        #expect(wallet.commitWithdraw(observed: 3, amount: 4) == .insufficient(balance: 3))
        #expect(wallet.currentBalance() == 8)
    }

    @Test("AtomicWallet 소액 연속 인출로 잔액을 소진한다")
    func testAtomicWalletRepeatedSmallWithdrawals() {
        let wallet = AtomicWallet(initialBalance: 3)
        #expect(wallet.withdraw(amount: 1) == .ok(remaining: 2))
        #expect(wallet.withdraw(amount: 1) == .ok(remaining: 1))
        #expect(wallet.withdraw(amount: 1) == .ok(remaining: 0))
        #expect(wallet.withdraw(amount: 1) == .insufficient(balance: 0))
    }

    @Test("WithdrawResult Equatable 비교")
    func testWithdrawResultEquatable() {
        #expect(WithdrawResult.ok(remaining: 1) == .ok(remaining: 1))
        #expect(WithdrawResult.ok(remaining: 1) != .ok(remaining: 2))
        #expect(WithdrawResult.insufficient(balance: 0) == .insufficient(balance: 0))
        #expect(WithdrawResult.invalidAmount == .invalidAmount)
        #expect(WithdrawResult.invalidAmount != .insufficient(balance: 0))
    }

    @Test("ConcurrentWithdrawStats Equatable 비교")
    func testConcurrentWithdrawStatsEquatable() {
        let left = ConcurrentWithdrawStats(successCount: 1, finalBalance: 0)
        let right = ConcurrentWithdrawStats(successCount: 1, finalBalance: 0)
        #expect(left == right)
        #expect(left != ConcurrentWithdrawStats(successCount: 2, finalBalance: 0))
    }
}
