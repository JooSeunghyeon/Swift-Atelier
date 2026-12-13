import Synchronization

/// 실패 설계: 잔액 읽기와 쓰기를 서로 다른 `withLock`으로 분리한다.
///
/// 관찰한 잔액으로 판단한 뒤 별도의 잠금에서 그 관찰값을 기준으로 대입하면
/// 두 잠금 사이에 다른 태스크가 끼어들어 갱신이 유실될 수 있다.
public final class SplitWallet: Sendable {
    private let balance: Mutex<Int>

    public init(initialBalance: Int) {
        self.balance = Mutex(initialBalance)
    }

    public func currentBalance() -> Int {
        balance.withLock { $0 }
    }

    /// 읽기 잠금과 쓰기 잠금을 분리한 인출.
    public func withdraw(amount: Int) -> WithdrawResult {
        guard amount > 0 else {
            return .invalidAmount
        }
        let observed = balance.withLock { $0 }
        guard observed >= amount else {
            return .insufficient(balance: observed)
        }
        return commitWithdraw(observed: observed, amount: amount)
    }

    /// 결정적 교차 재현용: 잔액만 읽는다.
    public func readBalance() -> Int {
        balance.withLock { $0 }
    }

    /// 결정적 교차 재현용: 이전에 읽은 관찰값으로 잔액을 덮어쓴다.
    public func commitWithdraw(observed: Int, amount: Int) -> WithdrawResult {
        guard amount > 0 else {
            return .invalidAmount
        }
        guard observed >= amount else {
            return .insufficient(balance: observed)
        }
        return balance.withLock { value in
            value = observed - amount
            return .ok(remaining: value)
        }
    }
}
