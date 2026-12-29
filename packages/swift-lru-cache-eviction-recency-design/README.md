# Swift LRU 캐시 eviction·recency 설계 비교

## 목적

썸네일·응답 캐시처럼 `String` 키와 고정 capacity를 쓰는 LRU에서, 나이브 배열 순서가 깨지는 지점과 O(n)·O(1) 올바른 설계를 비교한다.

1. `NaiveArrayLRU`: Dictionary + order 배열. `get`이 recency를 갱신하지 않고, 기존 키 `put`이 order에 중복을 넣으며, `removeFirst()`로 퇴출한다.
2. `FixedArrayLRU`: `firstIndex(of:)` + `remove(at:)`로 recency·중복을 바로잡지만 접근마다 O(n).
3. `LinkedListLRU`: Dictionary + 이중 연결 리스트(`next` strong / `prev` unowned(unsafe)), O(1) get/put/evict. capacity ≤ 0은 `invalidCapacity` throw. `removeAll`/`deinit`은 반복 unlink.

이 툴체인(Swift 6.3 RELEASE, Linux x86_64)에서 관측한 분기:

- capacity 3 · put a/b/c · get a×3 · put d: Naive는 `a` 퇴출, Fixed/Linked는 `b` 퇴출·order=`[c, a, d]`
- Naive 중복 갱신 후: orderLength=7, storageCount=2, 다음 put이 `hot`을 잘못 퇴출
- Naive `capacity <= 0`: 첫 put에서 empty `removeFirst` 트랩
- 강한 prev+next 변형: 캐시 해제 후 CountingBox liveCount=8(누수). LinkedListLRU는 0
- release 벤치(20_000 ops): capacity 1_000에서 Fixed≈37ms / Linked≈5ms, capacity 10_000에서 Fixed≈350ms / Linked≈6ms

내부 ARC 구현에 대한 추측은 단정하지 않는다. 위는 관측 사실이다.

## 실행 방법

### 빌드

```bash
cd packages/swift-lru-cache-eviction-recency-design
swift build
```

### 테스트 실행

```bash
cd packages/swift-lru-cache-eviction-recency-design
swift test
```

### Demo 실행

```bash
cd packages/swift-lru-cache-eviction-recency-design
swift run -c release LRUCacheDemo
```

### Bench 실행

```bash
cd packages/swift-lru-cache-eviction-recency-design
swift run -c release LRUCacheBench
```

## 파일 구성

### 라이브러리 타깃: LRUCacheDesign

**NaiveArrayLRU.swift**
- 설계 A: recency 미갱신, order 중복 append, `removeFirst` 퇴출
- capacity ≤ 0은 허용하되 첫 퇴출 시 트랩

**FixedArrayLRU.swift**
- 설계 B: 올바른 LRU, order 스캔 O(n)
- capacity ≤ 0은 `precondition` 실패

**LinkedListLRU.swift**
- 설계 C: O(1) 이중 연결 리스트, throw init, eviction 반환/`onEvict`, `removeValue`/`removeAll`, 반복 teardown

**LeakingLinkedListLRU.swift**
- 실패 변형: strong prev+next retain cycle 누수 증명용 (`init?`는 capacity ≤ 0에서 nil)

**ReferenceLRU.swift / SeededRNG.swift / Scenarios.swift / CountingBox.swift**
- 교차검증 오라클, 결정적 RNG, 데모·테스트 공용 시나리오, deinit 카운터

### 실행 타깃: LRUCacheDemo

결정적 시나리오로 hit/eviction/order drift/leak count를 출력한다. 성공 시 `ALL_CHECKS_PASSED`.

### 실행 타깃: LRUCacheBench

release 모드에서 capacity 1_000·10_000에 대해 Fixed vs Linked elapsed ms를 출력한다. 실행마다 수치가 달라진다.

### 테스트 타깃: LRUCacheDesignTests

총 27개 테스트 (`import Testing`, `@Test`, `#expect`). A 실패 모드, B 정확성·교차검증, C 보장·누수·200_000 teardown, capacity 경계를 포함한다.

## 테스트 결과

**환경:** Swift 6.3 (swift-6.3-RELEASE, Linux Ubuntu 24.04, x86_64)

```
✔ Test run with 27 tests in 1 suite passed after 0.229 seconds.
✔ Test run with 27 tests in 1 suite passed after 0.201 seconds.
✔ Test run with 27 tests in 1 suite passed after 0.216 seconds.
```

모든 테스트 통과 확인 (3회 실행, 플래키 없음)

## Demo 실제 출력

**환경:** Swift 6.3 (swift-6.3-RELEASE, Linux Ubuntu 24.04, x86_64), `swift run -c release LRUCacheDemo`

```
=== Swift LRU 캐시 eviction·recency 설계 비교 ===

## 1. NaiveArrayLRU — get이 recency를 갱신하지 않음
hits=3 misses=0 evicted=a remaining=["b", "c", "d"]
PASS: 자주 읽은 "a"가 퇴출됨 (evicted=a, hits=3)

## 2. FixedArrayLRU / LinkedListLRU — recency 갱신 후 "b" 퇴출
Fixed:  evicted=b order=["c", "a", "d"] hits=3
Linked: evicted=b order=["c", "a", "d"] hits=3
PASS: FixedArrayLRU: evicted=b, order=[c, a, d]
PASS: LinkedListLRU: evicted=b, order=[c, a, d]

## 3. NaiveArrayLRU — 중복 order 키로 길이 drift / 잘못된 퇴출
orderLength=7 storageCount=2 evicted=hot stillHasHot=false
PASS: order 배열 길이(7) > storage count(2)
PASS: 중복 때문에 "hot"이 잘못 퇴출되고 storage에서도 사라짐

## 4. capacity <= 0 정책
PASS: LinkedListLRU(capacity: 0) throws invalidCapacity
PASS: LeakingLinkedListLRU(capacity: -1) returns nil
NaiveArrayLRU(capacity: 0): 첫 put에서 empty removeFirst 트랩 (테스트에서 processExitsWith로 확인)

## 5. 강한 prev+next 누수 vs 올바른 LinkedListLRU
leakingLiveCount=8 correctLiveCount=0
PASS: LeakingLinkedListLRU 해제 후 CountingBox liveCount=8 (누수)
PASS: LinkedListLRU 해제 후 CountingBox liveCount=0

## 6. Fixed/Linked 시드 RNG 교차검증
PASS: FixedArrayLRU matches ReferenceLRU (seed=42, 500 ops)
PASS: LinkedListLRU matches ReferenceLRU (seed=42, 500 ops)

ALL_CHECKS_PASSED
```

## Bench 실제 출력

**환경:** 동일, `swift run -c release LRUCacheBench` (머신 의존)

```
=== LRUCacheDesign 벤치 (ContinuousClock, release, 비결정) ===

## capacity=1000 operations=20000
FixedArrayLRU:  37.187 ms
LinkedListLRU:  5.434 ms
ratio Fixed/Linked: 6.842x

## capacity=10000 operations=20000
FixedArrayLRU:  350.295 ms
LinkedListLRU:  5.850 ms
ratio Fixed/Linked: 59.875x
```

## 설계 비교 표

| 설계 | recency | order 중복 | get/put | capacity ≤ 0 | 해제 누수 |
|------|---------|------------|---------|--------------|-----------|
| NaiveArrayLRU | 미갱신(버그) | append 중복 | 사실상 깨진 LRU | put 시 트랩 | N/A |
| FixedArrayLRU | 올바름 | dedup | O(n) | precondition 트랩 | N/A |
| LeakingLinkedListLRU | 올바름 | 없음 | O(1) | `init?` → nil | strong prev+next 누수 |
| LinkedListLRU | 올바름 | 없음 | O(1) | throw `invalidCapacity` | 0 (반복 unlink) |
