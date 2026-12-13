import Synchronization

/// 중첩 잠금 시도 결과. 같은 Mutex에 이미 잠금이 있으면 `.busy`다.
public enum NestedLockAttempt<Value: Sendable>: Sendable, Equatable where Value: Equatable {
    case value(Value)
    case busy
}

/// 중첩 시도 보호: `withLockIfAvailable`로 재진입 시 교착 없이 `.busy`를 돌린다.
///
/// 같은 Mutex에 `withLock`을 중첩하면 교착이 나므로 이 타입은 절대 그렇게 호출하지 않는다.
public final class NestedLockProbe<Value: Sendable>: Sendable {
    private let mutex: Mutex<Value>

    public init(initialValue: Value) {
        self.mutex = Mutex(initialValue)
    }

    public func read() -> Value {
        mutex.withLock { $0 }
    }

    /// 잠금이 비어 있으면 body를 실행하고, 이미 잠겨 있으면 `.busy`를 반환한다.
    public func tryWithLockIfAvailable<R: Sendable & Equatable>(
        _ body: (inout Value) throws -> R
    ) rethrows -> NestedLockAttempt<R> {
        let maybeResult: R? = try mutex.withLockIfAvailable { value in
            try body(&value)
        }
        if let result = maybeResult {
            return .value(result)
        }
        return .busy
    }

    /// 잠금 안에서 같은 Mutex에 `withLockIfAvailable`을 다시 호출한다.
    /// 재진입은 실패하고 `.busy`가 나온다.
    public func probeReentryWhileHoldingLock() -> NestedLockAttempt<Value> where Value: Equatable {
        mutex.withLock { _ in
            let nested: Value? = mutex.withLockIfAvailable { inner in
                inner
            }
            if let nested {
                return .value(nested)
            }
            return .busy
        }
    }
}
