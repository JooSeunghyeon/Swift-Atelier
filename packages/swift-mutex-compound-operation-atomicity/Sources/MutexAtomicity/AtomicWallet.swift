import Synchronization

/// 올바른 설계: 한 번의 `withLock` 안에서 잔액 확인과 차감을 수행한다.
public final class AtomicWallet: Sendable {
    private let balance: Mutex<Int>

    public init(initialBalance: Int) {
        self.balance = Mutex(initialBalance)
    }

    public func currentBalance() -> Int {
        balance.withLock { $0 }
    }

    public func withdraw(amount: Int) -> WithdrawResult {
        guard amount > 0 else {
            return .invalidAmount
        }
        return balance.withLock { value in
            guard value >= amount else {
                return .insufficient(balance: value)
            }
            value -= amount
            return .ok(remaining: value)
        }
    }
}
