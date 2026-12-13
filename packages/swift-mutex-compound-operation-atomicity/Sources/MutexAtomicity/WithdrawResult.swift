/// 인출 연산의 명시적 결과.
public enum WithdrawResult: Sendable, Equatable {
    case ok(remaining: Int)
    case insufficient(balance: Int)
    case invalidAmount
}
