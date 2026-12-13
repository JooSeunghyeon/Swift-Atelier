import Synchronization

/// 트랜잭션 설계: 상태 사본에 body를 적용하고 throw 없이 끝나면 커밋한다.
/// throw하면 원본 상태는 유지된다(롤백).
public final class TransactionalStore<State: Sendable>: Sendable {
    private let state: Mutex<State>

    public init(initialState: State) {
        self.state = Mutex(initialState)
    }

    public func snapshot() -> State {
        state.withLock { $0 }
    }

    public func transaction<R>(_ body: (inout State) throws -> R) rethrows -> R {
        try state.withLock { current in
            var draft = current
            let result = try body(&draft)
            current = draft
            return result
        }
    }
}

/// 실패 대비: `withLock` 안에서 원본을 직접 변이하면 throw 후에도 변경이 남는다.
public final class NaiveStore<State: Sendable>: Sendable {
    private let state: Mutex<State>

    public init(initialState: State) {
        self.state = Mutex(initialState)
    }

    public func snapshot() -> State {
        state.withLock { $0 }
    }

    public func mutate<R>(_ body: (inout State) throws -> R) rethrows -> R {
        try state.withLock { current in
            try body(&current)
        }
    }
}
