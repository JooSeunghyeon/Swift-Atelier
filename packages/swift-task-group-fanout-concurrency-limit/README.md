# Swift TaskGroup 동시 실행 한도 및 결과 순서 설계

## 목적

Swift의 `withTaskGroup`을 사용할 때 발생하는 동시 실행 한도와 결과 순서 문제를 확인하고, 설계 대안을 비교한다.

질문: 항목 N개를 비동기로 처리할 때:
1. 모든 항목을 한 번에 `addTask`하면 동시 실행 수가 어떻게 되는가
2. 완료 순서로 결과를 받으면 입력 순서가 보존되는가
3. 동시 한도를 지키면서 입력 순서도 보존하는 설계는 무엇인가

## 구조

### 라이브러리 타깃: TaskGroupLimit

**ItemOutcome.swift**
- 작업 결과를 표현하는 enum
- `done(index: Int, value: Int)`: 성공적으로 완료된 작업
- `rejected(index: Int)`: capacity 초과로 거절된 작업

**Gate.swift**
- 결정적 완료 제어를 위한 actor
- `waitFor(index:)`: 특정 인덱스가 release될 때까지 대기
- `release(index:)`: 대기 중인 인덱스를 해제
- `releaseAll()`: 모든 대기 중인 인덱스를 해제 (releasedAll 플래그로 이후 waitFor도 즉시 통과)

**LimitedResource.swift**
- 동시 실행 한도를 추적하는 actor
- `acquire(index:)`: 한도 내에서만 허용, 초과 시 `capacityExceeded` throw
- `release()`: 실행 중 수를 감소, precondition으로 inFlight > 0 보장
- `getMaxInFlight()`: 최대 동시 실행 수 반환
- `getCompletedCount()`: 완료된 작업 수 반환

**TestHelpers.swift**
- `CompletionRecorder` actor: 완료 순서를 기록
- `waitUntil(maxYields:condition:)`: 조건 충족까지 대기 (상한 있는 폴링)

**PatternA.swift**
- 무제한 fan-out: 모든 항목을 한 번에 `addTask`
- 반환: `[ItemOutcome]` (done과 rejected 포함)
- 거절된 작업은 release() 호출하지 않음

**PatternB.swift**
- 완료 순서 append: `for await`로 받아 그대로 append
- 반환: `[Int]` (완료 순서)
- capacity ≥ 항목 수로 거절 없이 사용

**PatternC.swift**
- 청크 배치: capacity개씩 배치로 나누어 처리
- 배치 내에서 정렬하여 입력 순서 복원
- 배치 전체가 완료되어야 다음 배치 시작

**PatternD.swift**
- 슬라이딩 윈도 + 인덱스 태그: 처음 capacity개를 시작하고 `group.next()`로 하나씩 받으며 다음 항목 추가
- `(index, value)` 튜플로 받아 정렬하여 입력 순서 복원
- 슬롯 활용 극대화

### 실행 타깃: TaskGroupLimitDemo

4가지 주요 시나리오를 게이트로 제어하여 결정적으로 출력:
1. 패턴 A (20개, capacity 4): 수락 4, 거절 16
2. 패턴 B (5개, capacity 5, 역순 release): 순서 불일치
3. 패턴 C (8개, capacity 4): 0번만 미완료 상태에서 acceptedCount == 4 (배치 차단)
4. 패턴 D (8개, capacity 4): 0번만 미완료 상태에서 acceptedCount == 7 (슬라이딩 윈도)
5. 경계 케이스: 빈 입력, capacity 1, capacity 0/음수 거부

### 테스트 타깃: TaskGroupLimitTests

총 27개 테스트 (`@Test`, `import Testing`, `#expect`):
- LimitedResource 테스트 (5개)
- Gate 테스트 (1개)
- CompletionRecorder, waitUntil 테스트 (3개)
- 패턴 A 테스트 (2개)
- 패턴 B 테스트 (1개)
- 패턴 C 테스트 (6개)
- 패턴 D 테스트 (6개)
- 순서 보존 테스트 (2개)
- 기타 테스트 (1개)

## 실행 방법

### 테스트 실행

```bash
cd packages/swift-task-group-fanout-concurrency-limit
swift test
```

### Demo 실행

```bash
cd packages/swift-task-group-fanout-concurrency-limit
swift run TaskGroupLimitDemo
```

## 테스트 결과

**환경:** Swift 6.0.3 (Linux Ubuntu 24.04, x86_64)

```
✔ Test run with 27 tests passed after 0.003 seconds.
```

모든 테스트 통과 확인 (3회 실행, 플래키 없음)

## Demo 실제 출력

**환경:** Swift 6.0.3 (Linux Ubuntu 24.04, x86_64)

```
=== Swift TaskGroup 동시 실행 한도 및 순서 복원 설계 비교 ===

## 패턴 A - 무제한 fan-out (실패 설계)
20개 항목, capacity 4

| 항목 | 값 |
|------|------|
| 항목 수 | 20 |
| capacity | 4 |
| 수락 수 | 4 |
| 거절 수 | 16 |
| maxInFlight | 4 |
| 완료 후 inFlight | 0 |

문제: 모든 항목을 한 번에 addTask하면 capacity 초과 항목이 거절된다.

## 패턴 B - 완료 순서 append (실패 설계)
5개 항목, capacity 5, 역순 release

| 항목 | 값 |
|------|------|
| 항목 | [0, 1, 2, 3, 4] |
| release 순서 | 역순 [4, 3, 2, 1, 0] |
| 기대 결과 | [0, 2, 4, 6, 8] |
| 실제 결과 | [8, 6, 4, 2, 0] |
| 순서 일치 | false |
| maxInFlight | 5 |
| 거절 수 | 0 |

문제: for await로 받아 append하면 완료 순서에 의존하여 입력 순서가 보존되지 않는다.

## 패턴 C - 청크 배치 (한도 준수, 배치 차단)
8개 항목, capacity 4

| 항목 | 값 |
|------|------|
| 항목 수 | 8 |
| capacity | 4 |
| 0번만 미완료 상태 inFlight | 1 |
| 0번만 미완료 상태 acceptedCount | 4 |
| maxInFlight | 4 |
| 거절 수 | 0 |
| 결과 순서 일치 | true |

단점: 배치 전체가 완료되어야 다음 배치가 시작된다.

## 패턴 D - 슬라이딩 윈도 + 인덱스 태그 (최적 설계)
8개 항목, capacity 4

| 항목 | 값 |
|------|------|
| 항목 수 | 8 |
| capacity | 4 |
| 0번만 미완료 상태 inFlight | 4 |
| 0번만 미완료 상태 acceptedCount | 7 |
| maxInFlight | 4 |
| 거절 수 | 0 |
| 결과 순서 일치 | true |

장점: 슬라이딩 윈도로 한도를 지키고, 인덱스 태그로 순서를 복원한다.

## 경계 케이스

### 빈 입력
✓ 빈 입력 검증 통과

### capacity 1 (완전 직렬)
✓ capacity 1 검증 통과

### capacity 0 거부
✓ capacity 0 거부됨

### capacity 음수 거부
✓ capacity 음수 거부됨

ALL_CHECKS_PASSED
```

## 설계 비교 요약

| 패턴 | 한도 준수 | 순서 보존 | 슬롯 활용 | 거절 처리 |
|------|-----------|-----------|-----------|-----------|
| A. 무제한 fan-out | ✗ (거절 16) | - | - | done/rejected 구분 |
| B. 완료 순서 append | ✓ | ✗ (역순) | ✓ | - |
| C. 청크 배치 | ✓ | ✓ | ✗ (배치 차단) | - |
| D. 슬라이딩 윈도 | ✓ | ✓ | ✓ | - |

### 패턴별 실제 관찰 값

**패턴 A (20개, capacity 4):**
- 수락: 4개, 거절: 16개
- maxInFlight: 4
- 완료 후 inFlight: 0

**패턴 B (5개, capacity 5, 역순 release):**
- 기대 결과: [0, 2, 4, 6, 8]
- 실제 결과: [8, 6, 4, 2, 0]
- 순서 불일치

**패턴 C (8개, capacity 4, 0번만 미완료):**
- inFlight: 1 (0번만 실행 중)
- acceptedCount: 4 (4번 미시작, 배치 차단)
- maxInFlight: 4

**패턴 D (8개, capacity 4, 0번만 미완료):**
- inFlight: 4 (항상 capacity만큼 실행 중)
- acceptedCount: 7 (4, 5, 6번 시작됨, 슬라이딩 윈도)
- maxInFlight: 4

### A. 무제한 fan-out (실패 설계)

**문제**: 모든 항목을 한 번에 `addTask`하면 capacity 초과 항목이 거절된다.

```swift
await withTaskGroup(of: ItemOutcome.self) { group in
    for (index, item) in items.enumerated() {
        group.addTask {
            do {
                try await resource.acquire(index: index)
                await gate.waitFor(index: index)
                await resource.release()
                return .done(index: index, value: item * 2)
            } catch {
                return .rejected(index: index)
            }
        }
    }
}
```

**실제 결과 (capacity 4, 항목 20개):**
- 수락 4개, 거절 16개
- maxInFlight = 4
- 거절된 작업은 release()를 호출하지 않음

### B. 완료 순서 append (실패 설계)

**문제**: `for await`로 받아 append하면 완료 순서에 의존하여 입력 순서가 보존되지 않는다.

```swift
await withTaskGroup(of: (Int, Int).self) { group in
    for (index, item) in items.enumerated() {
        group.addTask { ... }
    }
    var results: [Int] = []
    for await (_, value) in group {
        results.append(value)
    }
    return results
}
```

**실제 결과 (5개, capacity 5, 역순 release):**
- 기대: [0, 2, 4, 6, 8]
- 실제: [8, 6, 4, 2, 0]
- 순서 불일치

### C. 청크 배치 (한도 준수, 순서 보존)

**장점**: capacity개씩 배치로 처리하여 한도를 지킨다.

**단점**: 배치 전체가 완료되어야 다음 배치가 시작된다.

```swift
let capacity = resource.capacity
var index = 0
while index < items.count {
    let chunkEndIndex = min(index + capacity, items.count)
    await withTaskGroup(of: (Int, Int).self) { group in
        // 배치 처리
        for await result in group {
            chunkResults.append(result)
        }
        chunkResults.sort { $0.0 < $1.0 }
    }
    index = chunkEndIndex
}
```

**실제 결과 (8개, capacity 4, 0번만 미완료):**
- inFlight = 1 (0번만 실행 중)
- acceptedCount = 4 (4번 미시작)
- maxInFlight ≤ 4, 거절 0

### D. 슬라이딩 윈도 + 인덱스 태그 (최적 설계)

**장점**: 슬라이딩 윈도로 한도를 지키고, 인덱스 태그로 순서를 복원한다.

**장점**: 하나 끝날 때마다 다음 항목을 추가하여 슬롯을 활용한다.

```swift
let capacity = resource.capacity
return await withTaskGroup(of: (Int, Int).self) { group in
    var nextIndex = 0
    while nextIndex < min(capacity, items.count) {
        group.addTask { ... }
        nextIndex += 1
    }
    var results: [(Int, Int)] = []
    while let result = await group.next() {
        results.append(result)
        if nextIndex < items.count {
            group.addTask { ... }
            nextIndex += 1
        }
    }
    results.sort { $0.0 < $1.0 }
    return results.map { $0.1 }
}
```

**실제 결과 (8개, capacity 4, 0번만 미완료):**
- inFlight = 4 (항상 capacity만큼 실행 중)
- acceptedCount = 7 (4, 5, 6번 시작됨)
- maxInFlight ≤ 4, 거절 0

**사용 사례:**
- API 호출 rate limit 준수
- 데이터베이스 연결 풀 관리
- 동시 다운로드 수 제한

## 경계 케이스

### 빈 입력

- 패턴 C, D 모두 즉시 빈 배열 반환
- 자원 접근 0회

### 항목 수 < capacity

- maxInFlight = 항목 수 (capacity보다 작음)
- 모든 항목이 동시에 시작될 수 있음

### capacity 1 (완전 직렬)

- maxInFlight = 1
- 시작 순서 = 입력 순서 (한 번에 하나씩만 실행)

### 같은 값 중복 입력

- 인덱스로 순서를 복원하므로 중복 값도 올바른 순서로 반환됨

### capacity 0 또는 음수

- 초기화 시 `ResourceError.invalidCapacity` throw

## 헷갈리는 점

### 1. group.next()는 언제 사용하는가

- `for await`는 그룹이 종료될 때까지 모든 결과를 순회
- `group.next()`는 하나씩 받아서 중간에 새 태스크를 추가할 수 있음
- 슬라이딩 윈도 패턴에서 필수

### 2. 인덱스 태그는 왜 필요한가

- TaskGroup은 완료 순서로 결과를 반환
- 입력 순서를 복원하려면 인덱스를 함께 반환하고 정렬

### 3. Gate는 왜 필요한가

- 테스트에서 완료 시점을 결정적으로 제어하기 위함
- 프로덕션 코드에서는 불필요 (실제 비동기 작업이 완료 시점을 결정)

### 4. waitUntil은 어떻게 작동하는가

- 조건이 충족될 때까지 Task.yield()를 반복
- maxYields로 무한 대기 방지
- 테스트에서 비동기 상태를 안전하게 대기

## 한계

### Swift 버전 의존성

- Swift 6.0 이상 필요 (swift-tools-version: 6.0)
- Language mode v6 사용 (.swiftLanguageMode(.v6))

### 스케줄링 결정론

- Gate로 완료 시점을 고정했지만, 시작 순서는 여전히 스케줄러에 의존
- 실제 환경에서는 패턴 A의 동시 실행 수가 다를 수 있음

### 측정하지 않은 것

- 실제 시간 측정 (벤치마크 없음)
- 메모리 사용량
- CPU 사용률
- 실제 네트워크 호출이나 I/O 작업

### 다루지 않은 것

- 자식 에러 전파·첫 에러 관찰 시점 (swift-async-let-sibling-cancellation-on-throw에서 다룸)
- 취소 전파 및 처리
- Result 배열로 실패 수집
- AsyncStream과의 조합
- Structured concurrency의 다른 패턴

## 권장 사항

### 동시 실행 한도가 필요할 때

1. **패턴 D (슬라이딩 윈도)를 우선 고려한다.**
   - 한도를 지키면서 슬롯을 최대한 활용
   - 인덱스 태그로 순서 복원

2. **패턴 C (청크 배치)는 단순함이 중요할 때 사용한다.**
   - 구현이 더 직관적
   - 배치 단위로 완료를 기다려야 할 때

3. **패턴 A, B는 피한다.**
   - 무제한 fan-out은 자원 고갈 위험
   - 완료 순서 의존은 순서 보장 불가

### 실제 프로덕션에서

- Gate는 제거하고 실제 비동기 작업을 사용
- LimitedResource 대신 Semaphore나 실제 자원 풀 사용
- 에러 처리 추가 (Result 타입 또는 throws 전파)
- 취소 처리 추가 (Task.isCancelled 확인)

## 결론

TaskGroup을 사용할 때:

1. **한도**: capacity개씩 제한하려면 슬라이딩 윈도 패턴 (패턴 D)을 사용한다.
2. **순서**: 입력 순서를 보존하려면 인덱스 태그를 사용하고 정렬한다.
3. **효율**: 하나 끝날 때마다 다음 항목을 추가하여 슬롯을 활용한다.
4. **결정론**: 테스트에서는 Gate와 waitUntil로 완료 시점을 제어하지만, 프로덕션에서는 실제 비동기 작업을 사용한다.
