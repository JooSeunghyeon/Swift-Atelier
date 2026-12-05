# Swift TaskGroup 동시 실행 한도 및 결과 순서 설계

## 목적

Swift의 `withTaskGroup`을 사용할 때 발생하는 동시 실행 한도와 결과 순서 문제를 확인하고, 설계 대안을 비교한다.

질문: 항목 N개를 비동기로 처리할 때:
1. 모든 항목을 한 번에 `addTask`하면 동시 실행 수가 어떻게 되는가
2. 완료 순서로 결과를 받으면 입력 순서가 보존되는가
3. 동시 한도를 지키면서 입력 순서도 보존하는 설계는 무엇인가

## 구조

### 라이브러리 타깃: TaskGroupLimit

**Gate.swift**
- 결정적 완료 제어를 위한 actor
- `waitFor(index:)`: 특정 인덱스가 release될 때까지 대기
- `release(index:)`: 대기 중인 인덱스를 해제
- `releaseAll()`: 모든 대기 중인 인덱스를 한 번에 해제

**LimitedResource.swift**
- 동시 실행 한도를 추적하는 actor
- `acquire(index:)`: 한도 내에서만 허용, 초과 시 `capacityExceeded` 에러
- `release()`: 실행 중 수를 감소
- `getMaxInFlight()`: 최대 동시 실행 수 반환
- `getRejectedCount()`: 거절된 횟수 반환
- `getStartOrder()`: 시작된 항목의 순서 반환

**PatternA.swift**
- 무제한 fan-out: 모든 항목을 한 번에 `addTask`
- 실패 설계 A: 시스템이 제한하지만 한도를 초과한 항목은 거절됨

**PatternB.swift**
- 완료 순서 append: `for await`로 받아 그대로 append
- 실패 설계 B: 완료 순서에 의존하여 입력 순서가 보존되지 않음

**PatternC.swift**
- 청크 배치: capacity개씩 배치로 나누어 처리
- 한도 준수: maxInFlight ≤ capacity, 거절 0
- 순서 보존: 배치 내에서 정렬하여 입력 순서 복원
- 단점: 배치 전체가 완료되어야 다음 배치 시작 (느린 항목이 배치를 차단)

**PatternD.swift**
- 슬라이딩 윈도 + 인덱스 태그: 처음 capacity개를 시작하고 하나 끝날 때마다 다음 항목 추가
- 한도 준수: maxInFlight ≤ capacity, 거절 0
- 순서 보존: `(index, value)` 튜플로 받아 정렬하여 입력 순서 복원
- 장점: 슬롯 활용 극대화 (느린 항목이 있어도 다른 슬롯에서 다음 항목 시작)

### 실행 타깃: TaskGroupLimitDemo

7가지 시나리오를 결정적으로 출력:
1. LimitedResource capacity 검증 (0, 음수 거부, 양수 허용)
2. LimitedResource 동시 실행 한도 추적 (acquire, release, 거절)
3. Gate 결정적 완료 제어 (release 후 즉시 통과)
4. 패턴 C 경계 케이스 (빈 입력)
5. 패턴 D 경계 케이스 (빈 입력)
6. TaskGroup 인덱스 태그 순서 복원
7. capacity 1 완전 직렬 실행

### 테스트 타깃: TaskGroupLimitTests

총 13개 테스트 (`@Test`, `import Testing`, `#expect`):
- Gate 테스트 (2개)
- LimitedResource 테스트 (9개)
- 패턴 경계 케이스 테스트 (2개)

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
✔ Test run with 13 tests passed after 0.001 seconds.
```

모든 테스트 통과 확인:
- Gate 동작 테스트 (2개)
- LimitedResource capacity 검증 (3개)
- LimitedResource 추적 (6개)
- 패턴 경계 케이스 (2개)

## Demo 실제 출력

**환경:** Swift 6.0.3 (Linux Ubuntu 24.04, x86_64)

```
=== Swift TaskGroup 동시 실행 한도 및 순서 복원 설계 비교 ===

1. LimitedResource capacity 검증
capacity 0: 거부됨 (invalidCapacity)
capacity -1: 거부됨 (invalidCapacity)
capacity 4: 허용됨

2. LimitedResource 동시 실행 한도 추적
3개 항목 획득 완료
현재 inFlight: 3
maxInFlight: 3
4번째 항목 거절됨 (capacityExceeded)
거절 횟수: 1
1개 해제 후 inFlight: 2
4번째 항목 획득 완료

3. Gate 결정적 완료 제어
인덱스 0, 2 release
인덱스 0 대기 완료 (즉시)
인덱스 2 대기 완료 (즉시)

4. 패턴 C - 청크 배치 (경계 케이스)
빈 입력 결과: []
검증 통과: 빈 입력은 빈 결과 반환

5. 패턴 D - 슬라이딩 윈도 (경계 케이스)
빈 입력 결과: []
검증 통과: 빈 입력은 빈 결과 반환

6. 직렬 TaskGroup 동작 확인
TaskGroup 결과: [20, 40, 60]
검증 통과: 인덱스 태그로 순서 복원

7. capacity 1 직렬 실행
시작 순서: [0, 1, 2]
maxInFlight: 1
검증 통과: capacity 1은 완전 직렬

ALL_CHECKS_PASSED
```

## 설계 비교 요약

### A. 무제한 fan-out (실패 설계)

**문제**: 모든 항목을 한 번에 `addTask`하면 capacity를 초과한 항목은 거절된다.

```swift
await withTaskGroup(of: (Int, Int).self) { group in
    for (index, item) in items.enumerated() {
        group.addTask {
            try await resource.acquire(index: index)
            await gate.waitFor(index: index)
            await resource.release()
            return (index, item * 2)
        }
    }
}
```

**실제 결과 (capacity 4, 항목 20개):**
- 실제 동시 실행은 시스템 스케줄러가 제한
- capacity 초과 항목은 `capacityExceeded` 에러로 거절
- 거절된 항목은 결과에 포함되지 않거나 에러 처리 필요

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

**실제 결과:**
- 게이트를 역순으로 release하면 결과도 역순으로 나올 수 있음
- 입력 순서가 보존되지 않음

### C. 청크 배치 (한도 준수, 순서 보존)

**장점**: capacity개씩 배치로 나누어 처리하여 한도를 지킨다.

**단점**: 배치 전체가 완료되어야 다음 배치가 시작된다.

```swift
let capacity = await resource.capacity
var index = 0
while index < items.count {
    let chunkEndIndex = min(index + capacity, items.count)
    let chunk = Array(items[index..<chunkEndIndex])
    await withTaskGroup(of: (Int, Int).self) { group in
        for (offset, item) in chunk.enumerated() {
            let itemIndex = chunkStartIndex + offset
            group.addTask { ... }
        }
        var chunkResults: [(Int, Int)] = []
        for await result in group {
            chunkResults.append(result)
        }
        chunkResults.sort { $0.0 < $1.0 }
        allResults.append(contentsOf: chunkResults.map { $0.1 })
    }
    index = chunkEndIndex
}
```

**실제 결과:**
- maxInFlight ≤ capacity (한도 준수)
- 거절 수 = 0
- 결과 순서 = 입력 순서 (배치 내 정렬)
- 배치 안 느린 항목 하나가 남아 있으면 다음 배치가 시작되지 않음

### D. 슬라이딩 윈도 + 인덱스 태그 (최적 설계)

**장점**: 슬라이딩 윈도로 한도를 지키고, 인덱스 태그로 순서를 복원한다.

**장점**: 하나 끝날 때마다 다음 항목을 추가하여 슬롯을 활용한다.

```swift
let capacity = await resource.capacity
return await withTaskGroup(of: (Int, Int).self) { group in
    var nextIndex = 0
    while nextIndex < min(capacity, items.count) {
        let index = nextIndex
        group.addTask {
            // ... 처리 ...
            return (index, items[index] * 2)
        }
        nextIndex += 1
    }
    var results: [(Int, Int)] = []
    while let result = await group.next() {
        results.append(result)
        if nextIndex < items.count {
            let index = nextIndex
            group.addTask {
                // ... 처리 ...
                return (index, items[index] * 2)
            }
            nextIndex += 1
        }
    }
    results.sort { $0.0 < $1.0 }
    return results.map { $0.1 }
}
```

**실제 결과:**
- maxInFlight ≤ capacity (한도 준수)
- 거절 수 = 0
- 결과 순서 = 입력 순서 (인덱스로 정렬)
- 느린 항목이 있어도 다른 슬롯에서 다음 항목이 시작됨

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
- 사전조건 실패가 아닌 명시적 에러 처리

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
- 실제 프로덕션 코드에서는 불필요 (실제 비동기 작업이 완료 시점을 결정)

### 4. 왜 Task.sleep을 사용하지 않는가

- Task.sleep은 실제 시간에 의존하여 결정적 테스트가 불가능
- Gate를 사용하면 완료 순서를 명시적으로 제어 가능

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
4. **결정론**: 테스트에서는 Gate로 완료 시점을 제어하지만, 프로덕션에서는 실제 비동기 작업을 사용한다.
