# Swift Mutex 복합 연산 원자성 설계

## 목적

`Synchronization.Mutex`로 잔액 같은 공유 상태를 보호할 때, 읽기와 쓰기를 `withLock` 두 번으로 나누면 왜 갱신이 유실되는지(초과 인출), 한 번의 `withLock` 안에 판단과 갱신을 넣으면 무엇이 보장되는지, `withLock` 안에서 throw하면 이미 바꾼 값은 어떻게 되는지, 중첩 잠금 시도는 어떻게 되는지를 확인하고 안전한 설계를 비교한다.

## 실행 방법

### 빌드

```bash
cd packages/swift-mutex-compound-operation-atomicity
swift build
```

### 테스트 실행

```bash
cd packages/swift-mutex-compound-operation-atomicity
swift test
```

### Demo 실행

```bash
cd packages/swift-mutex-compound-operation-atomicity
swift run MutexAtomicityDemo
```

## 파일 구성

### 라이브러리 타깃: MutexAtomicity

**WithdrawResult.swift**
- 인출 결과 enum: `ok(remaining:)`, `insufficient(balance:)`, `invalidAmount`

**SplitWallet.swift**
- 실패 설계: 읽기 `withLock`과 쓰기 `withLock`을 분리한다
- 결정적 교차 재현용 `readBalance` / `commitWithdraw(observed:amount:)`를 제공한다

**AtomicWallet.swift**
- 올바른 설계: 한 번의 `withLock` 안에서 잔액 확인과 차감을 수행한다
- 금액 `<= 0`은 `invalidAmount`로 거절한다

**TransactionalStore.swift**
- `TransactionalStore`: 상태 사본에 body를 적용하고 성공 시에만 커밋, throw 시 원본 유지
- `NaiveStore`: `withLock` 안에서 원본을 직접 변이하여 throw 후에도 변경이 남는 대비군

**NestedLockAttempt.swift**
- `withLockIfAvailable`로 잠금 중 재진입 시 `.busy`를 돌리는 얇은 보호
- 같은 Mutex에 `withLock`을 중첩하면 교착이므로 실행하지 않는다

**ConcurrentWithdraw.swift**
- `withTaskGroup`으로 Split/Atomic 동시 인출을 집계한다

### 실행 타깃: MutexAtomicityDemo

교차 유실, 원자 인출, 동시 실행(부등식 판정만), throw 롤백, 중첩, 경계를 검증하고 마지막에 `ALL_CHECKS_PASSED`를 출력한다. 비결정 수치는 그대로 찍지 않는다.

### 테스트 타깃: MutexAtomicityTests

총 24개 테스트 (`import Testing`, `@Test`, `#expect`).

## 테스트 결과

**환경:** Swift 6.3 (swift-6.3-RELEASE, Linux Ubuntu 24.04, x86_64)

```
✔ Test run with 24 tests in 1 suite passed after 0.010 seconds.
```

모든 테스트 통과 확인 (3회 실행, 플래키 없음)

## Demo 실제 출력

**환경:** Swift 6.3 (swift-6.3-RELEASE, Linux Ubuntu 24.04, x86_64)

```
=== Swift Mutex 복합 연산 원자성 설계 비교 ===

## 1. 결정적 교차 재현 (SplitWallet)
PASS: 교차 읽기 관찰값 둘 다 100
PASS: 교차 A 쓰기 결과 ok(remaining: 20)
PASS: 교차 B 쓰기 결과 ok(remaining: 20)
PASS: 교차 최종 잔액 20 (유실: 성공 2회인데 차감은 80)

## 2. AtomicWallet 동일 시나리오 (순차)
PASS: 원자 첫 인출 ok(remaining: 20)
PASS: 원자 둘째 인출 insufficient(balance: 20)
PASS: 원자 최종 잔액 20

## 3. 동시 실행 (비결정 수치는 부등식 판정만 출력)
PASS: 분리 버전: successCount >= 1000 이고 finalBalance == 0 (실제 successCount는 실행마다 다름)
PASS: 원자 버전: successCount == 1000 이고 finalBalance == 0

## 4. withLock 안 throw 후 값 유지 (NaiveStore)
PASS: NaiveStore throw 후에도 [1, 2, 3, 4]

## 5. 트랜잭션 롤백 (TransactionalStore)
PASS: TransactionalStore throw 시 원본 [1, 2, 3] 유지
PASS: TransactionalStore 성공 시 커밋

## 6. 중첩 잠금 시도 (withLockIfAvailable)
PASS: 잠금 밖 withLockIfAvailable는 value(42)
PASS: 잠금 중 재진입 withLockIfAvailable는 busy
참고: 같은 Mutex에 withLock을 중첩하면 교착이므로 실행하지 않는다.

## 7. 경계 케이스
PASS: 금액 0은 invalidAmount
PASS: 음수 금액은 invalidAmount
PASS: 잔액과 같은 금액은 ok(remaining: 0)
PASS: 잔액 0에서 인출은 insufficient
PASS: 잔액보다 1 큰 금액은 insufficient

ALL_CHECKS_PASSED
```

## 실제 재현 결과 표

### 1. 결정적 교차 재현 (순차 코드로 손교차)

| 단계 | 동작 | 관찰 |
|------|------|------|
| 초기 | `Mutex<Int>(100)` | 잔액 100 |
| A 읽기 | `withLock`으로 읽기 | 100 |
| B 읽기 | `withLock`으로 읽기 | 100 |
| A 쓰기 | 관찰값 기준 `100 - 80` 대입 | 잔액 20, 성공처럼 보임 |
| B 쓰기 | 관찰값 기준 `100 - 80` 대입 | 잔액 20, 성공처럼 보임 |

두 인출 모두 성공으로 보이며 합계 160이 나간 것처럼 응답되지만, 실제 차감은 80분(잔액 20)이다. 정상 설계라면 두 번째 인출은 거절되어야 한다.

### 2. 실제 동시 실행 (`withTaskGroup` 2000개, 금액 1, 초기 1000, `-O`)

| 설계 | 성공 횟수 | 최종 잔액 | 비고 |
|------|-----------|-----------|------|
| SplitWallet (읽기·쓰기 분리) | 이 환경 30회 표본에서 1004~1254 | 항상 0 | 비결정. 준비 단계 상자에서는 1001~1010 부근도 관찰됨 |
| AtomicWallet (한 잠금에 판단+갱신) | 매번 1000 | 매번 0 | 결정적 |

데모는 비결정 수치를 직접 출력하지 않고 부등식 판정(PASS/FAIL)만 출력한다.

### 3. `withLock` 안 throw와 롤백

| 설계 | append(4) 후 throw | 잠금 | 최종 값 |
|------|-------------------|------|---------|
| NaiveStore (원본 직접 변이) | throw 전파 | 풀림 | `[1, 2, 3, 4]` (롤백 없음) |
| TransactionalStore (사본 커밋) | throw 전파 | 풀림 | `[1, 2, 3]` (원본 유지) |

### 4. 중첩 잠금

| 상황 | API | 결과 |
|------|-----|------|
| 잠금 밖 | `withLockIfAvailable` | 값 반환 (`Optional`이 non-nil) |
| 같은 Mutex를 이미 잡은 채 | `withLockIfAvailable` | `nil` → 이 패키지는 `.busy`로 표현 |
| 같은 Mutex에 `withLock` 중첩 | (실행하지 않음) | 교착 위험이 있어 README에서만 설명한다 |

## 설계 비교 표

| 설계 | 보장 | 실패 모드 |
|------|------|-----------|
| A. SplitWallet | 개별 읽기/쓰기 구간만 직렬화 | 판단과 갱신 사이 TOCTOU로 초과 인출·갱신 유실 |
| B. AtomicWallet | 확인+차감이 한 임계 구역 | 없음(이 예제의 잔액 인출 범위에서) |
| C. TransactionalStore | throw 시 원본 유지, 성공 시 커밋 | body가 외부 부수효과를 내면 롤백 범위 밖 |
| C'. NaiveStore | 잠금 해제만 보장 | throw 전 변이가 그대로 남음 |
| D. NestedLockProbe | 재진입을 `.busy`로 거절 | `withLock` 중첩은 여전히 직접 호출하면 교착 |

## 헷갈리는 점

- Mutex로 감쌌다고 해서 복합 연산이 자동으로 원자적이지 않다. 잠금 경계를 연산 단위에 맞춰야 한다.
- `withLock` 클로저에서 throw해도 Mutex는 값을 롤백하지 않는다. 잠금만 해제된다.
- `withLockIfAvailable`가 `nil`을 주는 것은 “값이 없다”가 아니라 “지금 잠금을 못 얻었다”이다.
- 같은 Mutex에 `withLock`을 중첩하면 교착이 난다. 이 예제는 그 경로를 실행하지 않는다.

## 한계

- Swift 6.3 / Linux x86_64 / `-O` / Swift 6 언어 모드에서 확인했다.
- actor, 재진입 `await`, 락 순서 교착의 실제 실행, `os_unfair_lock`/`NSLock` 비교, 성능 벤치마크, Foundation 의존은 다루지 않는다.
- 입금 API는 두지 않아 Int 오버플로 입금 정책은 범위 밖이다.
- SplitWallet 동시 실행의 성공 횟수는 스케줄에 따라 달라지므로 정확값을 단언하지 않는다.

## 확인한 툴체인

```
Swift version 6.3 (swift-6.3-RELEASE)
Target: x86_64-unknown-linux-gnu
```
