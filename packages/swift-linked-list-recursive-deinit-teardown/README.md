# Swift 연결 리스트 재귀·반복 deinit 해제와 배열 아레나

## 목적

`final class Node { var next: Node? }` 형태의 긴 단일 연결 리스트에서 머리 참조 하나를 놓으면 왜 스택이 넘치는가(재귀 코드를 쓰지 않아도 ARC 해제가 `deinit`을 노드 수만큼 중첩한다), 반복 해제는 어떻게 중첩을 상수로 만드는가, 유일성 검사 없이 끊으면 다른 리스트와 공유한 꼬리가 어떻게 잘리는가, 배열 인덱스 아레나는 무엇이 다른가, 생성·해제 비용은 어떻게 다른지를 확인한다.

## 실행 방법

### 빌드

```bash
cd packages/swift-linked-list-recursive-deinit-teardown
swift build
```

### 테스트 실행

```bash
cd packages/swift-linked-list-recursive-deinit-teardown
swift test
```

### Demo 실행

```bash
cd packages/swift-linked-list-recursive-deinit-teardown
swift run DeinitTeardownDemo
```

### Bench 실행

```bash
cd packages/swift-linked-list-recursive-deinit-teardown
swift run -c release DeinitTeardownBench
```

## 파일 구성

### 라이브러리 타깃: DeinitTeardown

**DeinitDepthTracker.swift**
- `deinit` 진입 시 깊이 +1, 종료 시 -1을 기록한다
- 현재 깊이, 최대 깊이, `deinit` 횟수를 보관한다
- 테스트·데모마다 새 인스턴스를 쓴다

**RecursiveChainNode.swift**
- 실패 설계: `deinit` 안에서 `next = nil`로 자식 해제를 유발해 `deinit`이 노드 수만큼 중첩된다
- 긴 체인에서는 메인 스레드 스택(이 환경 ulimit -s 8192)을 넘긴다

**IterativeChainNode.swift**
- 올바른 설계: `Optional`에 대해 `isKnownUniquelyReferenced`로 유일한 다음 노드만 끊어 가며 반복 해제한다
- 공유 노드는 건드리지 않고 멈춘다
- 유일성 검사는 `Optional` 홀더에 해야 한다. 클래스 값을 다른 지역 변수에 바인딩한 뒤 검사하면 참조가 하나 더 생겨 검사가 실패한다

**UncheckedUnlinkNode.swift**
- 실패 설계: 유일성 검사 없이 `next`를 모두 끊는 반복 해제
- 다른 리스트가 공유하던 꼬리의 연결이 잘린다

**ArenaLinkedList.swift**
- `struct` + `[Node]` 배열 + `Int?` 인덱스 `next` + 머리 인덱스
- `pushFront` / `popFront` / 순회 / `count`, 빈 리스트 `pop`은 `nil`
- 리스트 값 전체를 놓으면 배열 한 번으로 해제된다

**ChainBuilders.swift**
- 체인 생성·길이·해제 측정·공유 꼬리 시나리오 헬퍼(모두 반복문)

### 실행 타깃: DeinitTeardownDemo

깊이, 공유 꼬리, 아레나 경계, 순회 일치를 검증하고 마지막에 `ALL_CHECKS_PASSED`를 출력한다. 크래시를 일으키지 않는다.

### 실행 타깃: DeinitTeardownBench

`ContinuousClock`으로 생성+해제 시간을 여러 회 측정해 중앙값을 출력한다. 실행마다 수치가 달라진다.

### 테스트 타깃: DeinitTeardownTests

총 24개 테스트 (`import Testing`, `@Test`, `#expect`). 재귀 대량 해제는 `#expect(processExitsWith: .failure)`로 자식 프로세스에서 확인한다.

## 테스트 결과

**환경:** Swift 6.3 (swift-6.3-RELEASE, Linux Ubuntu 24.04, x86_64), `ulimit -s 8192`

```
✔ Test run with 24 tests in 1 suite passed after 63.574 seconds.
```

모든 테스트 통과 확인 (3회 실행, 플래키 없음)

## Demo 실제 출력

**환경:** Swift 6.3 (swift-6.3-RELEASE, Linux Ubuntu 24.04, x86_64)

```
=== Swift 연결 리스트 재귀·반복 deinit 해제 설계 비교 ===

## 1. 재귀 해제 깊이
PASS: 재귀 노드 10: 최대 깊이 10, deinit 10회
PASS: 재귀 노드 1000: 최대 깊이 1000, deinit 1000회

## 2. 반복 해제 깊이
PASS: 반복 노드 10: 최대 깊이 2, deinit 10회
PASS: 반복 노드 1000: 최대 깊이 2, deinit 1000회

## 3. 공유 꼬리
PASS: 유일성 검사 반복 해제: deinit 1회, 꼬리 길이 5 보존
PASS: 검사 없는 반복 해제: deinit 5회, 꼬리 길이 1로 절단

## 4. ArenaLinkedList 경계
PASS: 빈 리스트 pop은 nil
PASS: 노드 1개 pop 값 42
PASS: 노드 1개 이후 pop은 nil
PASS: 노드 2개 순회 [2, 1]

## 5. 아레나와 연결 리스트 순회 동일
PASS: 아레나 순회와 IterativeChainNode 값 순회가 동일

## 6. 대규모 반복 해제 (결정적 판정만)
PASS: 반복 해제 노드 100000: 최대 깊이 2, deinit 100000회

ALL_CHECKS_PASSED
```

동일 출력이 3회 반복되었고 md5는 `0eeea84f23c972a6a2b13dc21729328c`로 같았다.

## 실제 재현 결과 표

### 1. 깊이·deinit 횟수 (추적기)

| 설계 | 노드 수 | 최대 중첩 깊이 | deinit 횟수 |
|------|---------|----------------|-------------|
| RecursiveChainNode | 1000 | 1000 | 1000 |
| IterativeChainNode | 1000 | 2 | 1000 |
| IterativeChainNode | 100000 | 2 | 100000 |

### 2. 공유 꼬리 (꼬리 노드 5 + 전용 머리 1)

| 설계 | 머리를 놓을 때 deinit | 남은 꼬리 길이 |
|------|----------------------|----------------|
| IterativeChainNode (유일성 검사) | 1 | 5 |
| UncheckedUnlinkNode (검사 없음) | 5 | 1 |

### 3. 대규모 해제·크래시 (`-c release`, `ulimit -s 8192`)

| 설계 | 노드 수 | 종료 |
|------|---------|------|
| RecursiveChainNode (`deinit`에서 `next = nil`) | 50000 | 정상 (exit 0) |
| RecursiveChainNode | 100000 | SIGSEGV (exit 139) |
| RecursiveChainNode | 1000000 | SIGSEGV (exit 139) |
| IterativeChainNode | 1000000 | 정상 (exit 0), 최대 깊이 2 |
| IterativeChainNode | 10000000 | 정상 (exit 0), 최대 깊이 2 |

크래시가 나는 정확한 경계 노드 수는 스택 크기·최적화에 따라 달라지므로 단언하지 않는다. 테스트는 이 환경에서 확실히 실패하는 규모(200000)를 자식 프로세스 exit 테스트로만 확인한다.

참고: 이 툴체인에서 `deinit` 본문이 비어 있는 단순 `class Node { var next: Node? }`는 속성 해제 경로가 달라 대량에서도 스택 오버플로가 나지 않을 수 있다. 중첩 `deinit`과 크래시를 재현·측정하기 위해 `RecursiveChainNode`는 `deinit` 안에서 `next = nil`로 해제를 유발한다.

## 설계 비교 표

| 설계 | 스택 깊이 | 공유 꼬리 | 해제 단위 | 실패 모드 |
|------|-----------|-----------|-----------|-----------|
| A. RecursiveChainNode | 노드 수에 비례 | (단독 체인 기준) | 노드마다 중첩 `deinit` | 긴 체인에서 SIGSEGV |
| B. IterativeChainNode | 상수(관측 최대 2) | 보존 | 유일한 후속만 반복 unlink | 없음(이 예제 범위) |
| C. UncheckedUnlinkNode | 상수에 가깝다 | 절단 | 유일성 무시하고 끊음 | 다른 리스트 꼬리 손상 |
| D. ArenaLinkedList | 해당 없음(값 타입 배열) | 인덱스 공유 모델을 쓰지 않음 | 배열 버퍼 한 번 | 잘못된 인덱스 접근은 API로 노출하지 않음 |

## 벤치 결과

**환경:** Swift 6.3, Linux x86_64, `swift run -c release DeinitTeardownBench`

이 환경 측정값이며 실행마다 다르다. 크기 순서만 참고한다.

| 대상 | 규모 | 5회 중앙값 (이 환경) |
|------|------|----------------------|
| IterativeChainNode 생성+해제 | 1000000 | 0.119079 s |
| ArenaLinkedList 생성+해제 | 1000000 | 0.072459 s |
| RecursiveChainNode 생성+해제 | 10000만 측정 | 0.001292 s |

RecursiveChainNode 1000000개는 크래시하므로 벤치에서 제외한다. 같은 1000000 규모에서는 아레나가 반복 클래스 체인보다 빠른 편이었다.

## 헷갈리는 점

- 사용자 코드에 재귀 함수가 없어도, `deinit` 안에서(또는 그와 같이) `next`를 놓으면 자식 `deinit`이 같은 스택에 중첩된다.
- `isKnownUniquelyReferenced`는 `Optional` 변수에 대해 호출해야 한다. `while var n = cur, isKnownUniquelyReferenced(&n)`처럼 클래스 바인딩 후 검사하면 디버그에서 참조가 둘이라 검사가 실패하고, 사실상 재귀 해제와 같아질 수 있다.
- 유일성 검사 없는 반복 unlink는 스택은 지켜도 공유 구조를 깨뜨린다.
- 아레나는 노드를 클래스로 두지 않으므로 `deinit` 중첩 문제 자체가 없다. 대신 인덱스 유효성과 슬롯 재사용 정책을 따로 설계해야 한다.

## 한계

- Swift 6.3 / Linux x86_64 / `ulimit -s 8192` / Swift 6 언어 모드에서 확인했다.
- 순환 참조·weak/unowned, 순회·탐색 알고리즘, 스레드 스택 크기 조정, Foundation, 크래시 직전 print 유실은 다루지 않는다.
- 크래시 경계 노드 수는 환경 의존이라 테스트로 단언하지 않는다.
- 벤치 수치는 비결정이며 회귀 기준으로 쓰지 않는다.

## 확인한 툴체인

```
Swift version 6.3 (swift-6.3-RELEASE)
Target: x86_64-unknown-linux-gnu
```
