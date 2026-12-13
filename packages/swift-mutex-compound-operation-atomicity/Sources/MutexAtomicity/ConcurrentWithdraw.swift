/// 동시 인출 집계 결과.
public struct ConcurrentWithdrawStats: Sendable, Equatable {
    public let successCount: Int
    public let finalBalance: Int

    public init(successCount: Int, finalBalance: Int) {
        self.successCount = successCount
        self.finalBalance = finalBalance
    }
}

/// SplitWallet에 대해 동일 금액을 동시 인출한다. 결과는 비결정적일 수 있다.
public func runConcurrentSplitWithdrawals(
    initialBalance: Int,
    amount: Int,
    taskCount: Int
) async -> ConcurrentWithdrawStats {
    let wallet = SplitWallet(initialBalance: initialBalance)
    let successCount = await withTaskGroup(of: Bool.self) { (group: inout TaskGroup<Bool>) -> Int in
        for _ in 0..<taskCount {
            group.addTask {
                if case .ok = wallet.withdraw(amount: amount) {
                    return true
                }
                return false
            }
        }
        var count = 0
        for await succeeded in group {
            if succeeded {
                count += 1
            }
        }
        return count
    }
    return ConcurrentWithdrawStats(
        successCount: successCount,
        finalBalance: wallet.currentBalance()
    )
}

/// AtomicWallet에 대해 동일 금액을 동시 인출한다. 성공 횟수는 잔액/금액과 일치해야 한다.
public func runConcurrentAtomicWithdrawals(
    initialBalance: Int,
    amount: Int,
    taskCount: Int
) async -> ConcurrentWithdrawStats {
    let wallet = AtomicWallet(initialBalance: initialBalance)
    let successCount = await withTaskGroup(of: Bool.self) { (group: inout TaskGroup<Bool>) -> Int in
        for _ in 0..<taskCount {
            group.addTask {
                if case .ok = wallet.withdraw(amount: amount) {
                    return true
                }
                return false
            }
        }
        var count = 0
        for await succeeded in group {
            if succeeded {
                count += 1
            }
        }
        return count
    }
    return ConcurrentWithdrawStats(
        successCount: successCount,
        finalBalance: wallet.currentBalance()
    )
}
