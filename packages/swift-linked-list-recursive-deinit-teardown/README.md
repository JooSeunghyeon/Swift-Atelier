# Swift 연결 리스트 재귀·반복 deinit 해제와 배열 아레나

## 목적

긴 단일 연결 리스트에서 `deinit` 본문이 `next`를 직접 놓을 때(예: `next = nil`) 자식 `deinit`이 중첩되어 스택이 넘치는 지점과, `deinit`이 없거나 `next`를 건드리지 않는 노드는 같은 규모에서도 정상 종료하는 분기를 확인한다. 이어서 유일성 검사 반복 해제·공유 꼬리 절단·배열 인덱스 아레나 해제·생성·해제 비용을 비교한다.

이 툴체인(Swift 6.3 RELEASE, Linux x86_64, `ulimit -s 8192`)에서 관측한 분기:

- `deinit`이 없는 노드, 또는 `deinit`이 카운터만 올리고 `next`를 건드리지 않는 노드: 머리 하나만 놓아도 1,000,000·10,000,000개에서 exit 0
- `deinit` 본문에서 `next = nil`을 하는 노드: 100,000개부터 exit 139(SIGSEGV)

내부 런타임 구현에 대한 추측은 단정하지 않는다. 위는 관측 사실이다.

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
- `recordDeinitCountOnly()`는 깊이 없이 `deinit` 횟수만 센다
- 테스트·데모마다 새 인스턴스를 쓴다

**PlainChainNode.swift**
- 대비군: 사용자 `deinit` 없음

**CountingOnlyChainNode.swift**
- 대비군: `deinit`에서 카운트만 올리고 `next`는 건드리지 않음

**RecursiveChainNode.swift**
- 실패 설계: `deinit` 안에서 `next = nil`로 자식 해제를 유발해 `deinit`이 노드 수만큼 중첩된다
- 긴 체인에서는 메인 스레드 스택(이 환경 ulimit -s 8192)을 넘긴다

**IterativeChainNode.swift**
- 올바른 설계: `Optional`에 대해 `isKnownUniquelyReferenced`로 유일한 다음 노드만 끊어 가며 반복 해제한다
- 공유 노드는 건드리지 않고 멈춘다
- 유일성 검사는 `Optional` 홀더에 한다. 클래스 바인딩 후 검사 형태는 아래 관측을 참고한다

**UncheckedUnlinkNode.swift**
- 실패 설계: 유일성 검사 없이 `next`를 모두 끊는 반복 해제
- 다른 리스트가 공유하던 꼬리의 연결이 잘린다

**ArenaLinkedList.swift**
- `struct` + `[Node]` 배열 + `Int?` 인덱스 `next` + 머리 인덱스
- `pushFront` / `popFront` / 순회 / `count`, 빈 리스트 `pop`은 `nil`
- `popFront`는 머리 인덱스만 옮기고 배열 슬롯은 지우지 않는다. `count`는 순회라 O(n)이다
- 리스트 값 전체를 놓으면 배열 버퍼가 한 번에 해제된다

**ChainBuilders.swift**
- 체인 생성·길이·해제 측정·공유 꼬리 시나리오 헬퍼(모두 반복문)

### 실행 타깃: DeinitTeardownDemo

깊이, 공유 꼬리, 아레나 경계, 순회 일치를 검증하고 마지막에 `ALL_CHECKS_PASSED`를 출력한다. 크래시를 일으키지 않는다.

### 실행 타깃: DeinitTeardownBench

`ContinuousClock`으로 생성+해제 시간을 여러 회 측정해 중앙값을 출력한다. 실행마다 수치가 달라진다.

### 테스트 타깃: DeinitTeardownTests

총 28개 테스트 (`import Testing`, `@Test`, `#expect`). Plain·CountingOnly 1,000,000개 해제는 `#expect(processExitsWith: .success)`, RecursiveChainNode 200,000개 해제는 `#expect(processExitsWith: .failure)`로 자식 프로세스에서 확인한다.

## 테스트 결과

**환경:** Swift 6.3 (swift-6.3-RELEASE, Linux Ubuntu 24.04, x86_64), `ulimit -s 8192`

```
✔ Test run with 28 tests in 1 suite passed after 63.376 seconds.
```

모든 테스트 통과 확인 (3회 실행, 플래키 없음)

## Demo 실제 출력

**환경:** Swift 6.3 (swift-6.3-RELEASE, Linux Ubuntu 24.04, x86_64)

```
=== Swift 연결 리스트 재귀·반복 deinit 해제 설계 비교 ===

## 1. deinit 없음 / next 미접촉 (소규모 결정적 확인)
PASS: PlainChainNode 1000개 머리 해제 완료
PASS: CountingOnly 1000: deinitCount 1000, maxDepth 0

## 2. 재귀 해제 깊이 (deinit에서 next = nil)
PASS: 재귀 노드 10: 최대 깊이 10, deinit 10회
PASS: 재귀 노드 1000: 최대 깊이 1000, deinit 1000회

## 3. 반복 해제 깊이
PASS: 반복 노드 10: 최대 깊이 2, deinit 10회
PASS: 반복 노드 1000: 최대 깊이 2, deinit 1000회

## 4. 공유 꼬리
PASS: 유일성 검사 반복 해제: deinit 1회, 꼬리 길이 5 보존
PASS: 검사 없는 반복 해제: deinit 5회, 꼬리 길이 1로 절단

## 5. ArenaLinkedList 경계
PASS: 빈 리스트 pop은 nil
PASS: 노드 1개 pop 값 42
PASS: 노드 1개 이후 pop은 nil
PASS: 노드 2개 순회 [2, 1]

## 6. 아레나와 연결 리스트 순회 동일
PASS: 아레나 순회와 IterativeChainNode 값 순회가 동일

## 7. 대규모 반복 해제 (결정적 판정만)
PASS: 반복 해제 노드 100000: 최대 깊이 2, deinit 100000회

ALL_CHECKS_PASSED
```

동일 출력이 3회 반복되었고 md5는 `36a5be807dce1d383e75aaf0a127c7df`로 같았다.

## 실제 재현 결과 표

### 1. 깊이·deinit 횟수 (추적기)

| 설계 | 노드 수 | 최대 중첩 깊이 | deinit 횟수 |
|------|---------|----------------|-------------|
| RecursiveChainNode (`next = nil`) | 1000 | 1000 | 1000 |
| IterativeChainNode | 1000 | 2 | 1000 |
| IterativeChainNode | 100000 | 2 | 100000 |
| CountingOnlyChainNode (`next` 미접촉) | 1000 | 0 | 1000 |

### 2. 공유 꼬리 (꼬리 노드 5 + 전용 머리 1)

| 설계 | 머리를 놓을 때 deinit | 남은 꼬리 길이 |
|------|----------------------|----------------|
| IterativeChainNode (유일성 검사) | 1 | 5 |
| UncheckedUnlinkNode (검사 없음) | 5 | 1 |

### 3. 대규모 해제·크래시 (`ulimit -s 8192`)

| 설계 | 빌드 | 노드 수 | 종료 |
|------|------|---------|------|
| PlainChainNode (`deinit` 없음) | debug / release `-O` | 1000000 | 정상 (exit 0) |
| PlainChainNode | debug / release `-O` | 10000000 | 정상 (exit 0) |
| CountingOnlyChainNode (`next` 미접촉) | debug / release `-O` | 1000000 | 정상 (exit 0) |
| CountingOnlyChainNode | debug / release `-O` | 10000000 | 정상 (exit 0) |
| RecursiveChainNode (`deinit`에서 `next = nil`) | release `-O` | 50000 | 정상 (exit 0) |
| RecursiveChainNode | release `-O` | 100000 | SIGSEGV (exit 139) |
| RecursiveChainNode | release `-O` | 1000000 | SIGSEGV (exit 139) |
| IterativeChainNode | release `-O` | 1000000 | 정상 (exit 0), 최대 깊이 2 |
| IterativeChainNode | release `-O` | 10000000 | 정상 (exit 0), 최대 깊이 2 |

크래시가 나는 정확한 경계 노드 수는 스택 크기·최적화에 따라 달라지므로 단언하지 않는다. 테스트는 RecursiveChainNode 실패를 200000, Plain·CountingOnly 성공을 1000000으로 자식 프로세스 exit 테스트한다.

### 4. 바인딩 후 유일성 검사 형태 (관측)

형태: `var cur = next; next = nil; while var n = cur, isKnownUniquelyReferenced(&n) { cur = nil; let nx = n.next; n.next = nil; cur = nx }`

| 빌드 | 노드 1000 | 관측 최대 깊이 |
|------|-----------|----------------|
| `swiftc` (debug, `-O` 없음) | 1000 | 1000 |
| `swiftc -O` (release) | 1000 | 2 |

이 패키지의 `IterativeChainNode`는 `Optional` 홀더에 `isKnownUniquelyReferenced`를 호출하는 형태를 쓴다.

## 설계 비교 표

| 설계 | 스택 깊이 | 공유 꼬리 | 해제 단위 | 실패 모드 |
|------|-----------|-----------|-----------|-----------|
| PlainChainNode | 이 툴체인 대량 관측에서 오버플로 없음 | (단독 체인) | 런타임 속성 해제 | 없음(관측 범위) |
| CountingOnlyChainNode | 이 툴체인 대량 관측에서 오버플로 없음 | (단독 체인) | `deinit`은 카운트만, `next`는 이후 속성 해제 | 없음(관측 범위) |
| A. RecursiveChainNode | 노드 수에 비례 | (단독 체인 기준) | `deinit`에서 `next = nil`로 중첩 | 긴 체인에서 SIGSEGV |
| B. IterativeChainNode | 상수(관측 최대 2) | 보존 | 유일한 후속만 반복 unlink | 없음(이 예제 범위) |
| C. UncheckedUnlinkNode | 상수에 가깝다 | 절단 | 유일성 무시하고 끊음 | 다른 리스트 꼬리 손상 |
| D. ArenaLinkedList | 해당 없음(값 타입 배열) | 인덱스 공유 모델을 쓰지 않음 | 리스트 값 폐기 시 배열 버퍼 한 번 | `popFront` 슬롯은 배열에 남음 |

## 벤치 결과

**환경:** Swift 6.3, Linux x86_64, `swift run -c release DeinitTeardownBench`

이 환경 측정값이며 실행마다 다르다. 크기 순서만 참고한다.

| 대상 | 규모 | 5회 중앙값 (이 환경) |
|------|------|----------------------|
| IterativeChainNode 생성+해제 | 1000000 | 0.116489 s |
| ArenaLinkedList 생성+해제 | 1000000 | 0.069275 s |
| RecursiveChainNode 생성+해제 | 10000만 측정 | 0.001324 s |

RecursiveChainNode 1000000개는 크래시하므로 벤치에서 제외한다. 같은 1000000 규모에서는 아레나가 반복 클래스 체인보다 빠른 편이었다.

## 헷갈리는 점

- `final class Node { var next: Node? }`만으로 머리가 길다고 해서 항상 스택이 넘치는 것은 아니다. 이 툴체인에서는 `deinit`이 없거나 `next`를 건드리지 않으면 대량 해제도 정상 종료했고, `deinit`에서 `next = nil`을 할 때 중첩이 관측·크래시로 이어졌다.
- `while var n = cur, isKnownUniquelyReferenced(&n)` 형태는 위 표처럼 debug에서 최대 깊이 1000, `-O`에서 2로 관측되었다. 안정적으로 상수 깊이를 원하면 `Optional` 홀더에 유일성을 검사한다.
- 유일성 검사 없는 반복 unlink는 스택은 지켜도 공유 구조를 깨뜨린다.
- 아레나는 노드를 클래스로 두지 않으므로 `deinit` 중첩 문제 자체가 없다. `popFront`는 값을 반환하고 머리 인덱스만 옮기며, 꺼낸 슬롯은 배열에 남는다. `count`는 살아 있는 링크만 순회하므로 O(n)이다.

## 한계

- Swift 6.3 / Linux x86_64 / `ulimit -s 8192` / Swift 6 언어 모드에서 확인했다.
- 순환 참조·weak/unowned, 순회·탐색 알고리즘, 스레드 스택 크기 조정, Foundation, 크래시 직전 print 유실은 다루지 않는다.
- 크래시 경계 노드 수는 환경 의존이라 테스트로 단언하지 않는다.
- 벤치 수치는 비결정이며 회귀 기준으로 쓰지 않는다.
- ArenaLinkedList는 슬롯 재사용·압축을 하지 않는다.

## 확인한 툴체인

```
Swift version 6.3 (swift-6.3-RELEASE)
Target: x86_64-unknown-linux-gnu
```
