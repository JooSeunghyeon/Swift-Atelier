# Swift CollectionDifference 적용 순서 및 비교 술어 설계

## 목적

Swift의 `CollectionDifference`를 받아 배열에 적용할 때 발생하는 적용 순서 문제와 비교 술어에 따른 차이 감지 범위를 확인한다.

질문:
1. 변경을 어떤 순서로 적용해야 하는가
2. 원소 비교 기준(기본 Equatable vs id 술어)에 따라 차이에 무엇이 담기거나 빠지는가
3. id 기준 차이를 적용하면 내용 변경이 반영되지 않는가

## 실행 방법

### 빌드

```bash
cd packages/swift-collection-difference-application-order
swift build
```

### 테스트 실행

```bash
cd packages/swift-collection-difference-application-order
swift test
```

### Demo 실행

```bash
cd packages/swift-collection-difference-application-order
swift run DifferenceOrderDemo
```

## 파일 구성

### 라이브러리 타깃: DifferenceOrder

**ApplyOutcome.swift**
- 적용 결과를 트랩 없이 표현하는 enum
- `applied([Element])`: 적용 성공
- `indexOutOfRange(step: Int, offset: Int)`: 범위 밖 접근 감지
- `cannotApply`: stdlib applying이 nil을 반환

**ApplicationStrategies.swift**
- 전략 A: `applyListedOrder` - 나열 순서 적용 (올바른 설계)
- 전략 B: `applyReversedOrder` - 역순 적용 (실패 설계)
- 전략 C: `applyInsertionsFirst` - 삽입 먼저 적용 (실패 설계)
- 전략 D: `applyRegroupedRemovesAscendingInsertsDescending` - 삭제 오름차순, 삽입 내림차순 (실패 설계)
- 전략 E: `applyViaStdlib` - stdlib `applying(_:)` 래퍼

**PredicateComparison.swift**
- 보정 F: `applyWithContentUpdate` - id 기준 이동 적용 후 내용 갱신

### 실행 타깃: DifferenceOrderDemo

main.swift에서 모든 전략과 비교 술어 사례를 실행하고 결과를 출력한다.

### 테스트 타깃: DifferenceOrderTests

총 25개 테스트 (`@Test`, `import Testing`, `#expect`)

## 테스트 결과

**환경:** Swift 6.3.3 (Linux Ubuntu 24.04, x86_64)

```
✔ Test run with 25 tests in 1 suite passed after 0.002 seconds.
```

모든 테스트 통과 확인 (3회 실행, 플래키 없음)

## Demo 실제 출력

**환경:** Swift 6.3.3 (Linux Ubuntu 24.04, x86_64)

```
=== Swift CollectionDifference 적용 순서 및 비교 술어 설계 ===

## 전략 A - 나열 순서 (올바른 설계)
PASS: 전략 A 첫 번째 사례 성공: ["a", "c", "b", "e"]

## 전략 B - 역순 (실패 설계)
PASS: 전략 B 첫 번째 사례 실패 (예상): ["a", "b", "c", "d"]

## 전략 C - 삽입 먼저 (실패 설계)
PASS: 전략 C 첫 번째 사례 실패 (예상): ["a", "b", "c", "d"]

## 전략 D - 재정렬 (실패 설계)
PASS: 전략 D 범위 밖 접근 (예상): step 2, offset 2

## 전략 E - stdlib applying
PASS: stdlib applying 성공: ["a", "c", "b", "e"]
PASS: stdlib applying 짧은 기준 cannotApply (예상)

## 비교 술어: 기본 Equatable vs id 술어
PASS: 기본 Equatable: 내용 변경 감지 (diff count 2)
PASS: id 술어: 내용 변경 무시 (diff count 0)
PASS: id 술어 적용: 옛 내용 유지 (b)

## 보정 F - 이동+내용 갱신
PASS: 보정 F 이동+내용 갱신 성공: [(2:B), (1:a), (3:c)]

## 경계 케이스
PASS: 빈 old 삽입: ["a", "b"]
PASS: 빈 new 삭제: 개수 0
PASS: 같은 목록 빈 diff
PASS: 중복 원소 성공: ["x", "y", "x", "x"]

ALL_CHECKS_PASSED
```

## 실제 재현 결과 표

### 1. 적용 순서 확인

**첫 번째 사례:** `["a","b","c","d"]` -> `["a","c","b","e"]`

diff 나열 순서:
- remove(3, d)
- remove(1, b)
- insert(2, b)
- insert(3, e)

| 전략 | 결과 | 목표 일치 |
|------|------|-----------|
| A. 나열 순서 | ["a","c","b","e"] | 성공 |
| B. 역순 | ["a","b","c","d"] | 실패 |
| C. 삽입 먼저 | ["a","b","c","d"] | 실패 |
| D. 재정렬 | indexOutOfRange(step: 2, offset: 2) | 실패 |
| E. stdlib applying | ["a","c","b","e"] | 성공 |

**두 번째 사례:** `["a","b","c"]` -> `["c","b","a"]`

diff 나열 순서:
- remove(1, b)
- remove(0, a)
- insert(1, b)
- insert(2, a)

| 전략 | 결과 | 목표 일치 |
|------|------|-----------|
| A. 나열 순서 | ["c","b","a"] | 성공 |
| B. 역순 | ["b","a","c"] | 실패 |

**세 번째 사례:** `["1","2","3","4","5"]` -> `["5","1","2"]`

| 전략 | 결과 | 목표 일치 |
|------|------|-----------|
| A. 나열 순서 | ["5","1","2"] | 성공 |

**관찰 패턴:**
- diff의 나열 순서는 삭제가 offset 내림차순, 그 뒤 삽입이 offset 오름차순으로 이어진다
- 이 순서대로 적용하면 올바른 결과를 얻는다
- 역순, 삽입 먼저, 재정렬은 모두 실패한다

### 2. Array.applying(_:) 동작

| 기준 배열 | diff | 결과 |
|-----------|------|------|
| 올바른 기준 ["a","b","c","d"] | 위 diff1 | Optional(["a","c","b","e"]) |
| 짧은 기준 ["a","b"] | 위 diff1 | nil |
| ["a","b","c","d"] | 범위 밖 diff (remove offset: 9) | nil |

### 3. 비교 술어에 따른 차이

**사례:** `Row(id, name)` 구조체, `[(1,a),(2,b),(3,c)]` -> `[(1,a),(2,B),(3,c)]` (id 2 이름만 변경)

| 비교 기준 | diff 개수 | diff 내용 |
|-----------|----------|-----------|
| 기본 Equatable | 2 | remove(1, (2,b)), insert(1, (2,B)) |
| id 술어 `{ $0.id == $1.id }` | 0 | (빈 차이) |

**사례:** `[(1,a),(2,b),(3,c)]` -> `[(2,B),(1,a),(3,c)]` (이동+수정)

| 비교 기준 | inferringMoves | diff 내용 |
|-----------|----------------|-----------|
| 기본 Equatable | 적용 | remove(1, (2,b)), insert(0, (2,B)) (move 표시 없음) |
| id 술어 | 적용 | remove(0, (1,a), assoc: 1), insert(1, (1,a), assoc: 0) |

**id 술어 applying 결과:**
- `[(1,a),(2,b),(3,c)]`에 id 술어 diff 적용 -> `[(2,b),(1,a),(3,c)]`
- 목표 `[(2,B),(1,a),(3,c)]`의 `(2,B)`가 반영되지 않고 옛 내용 `(2,b)`가 유지됨

**보정 F (이동+내용 갱신):**
- id 술어 diff를 적용하고, 같은 id의 위치에서 내용을 새 값으로 교체
- 결과: `[(2,B),(1,a),(3,c)]` (목표와 일치)

## 설계 비교 요약

| 전략 | 순서 보존 | 범위 안전 | stdlib | 비고 |
|------|-----------|-----------|--------|------|
| A. 나열 순서 | 성공 | 성공 | - | 올바른 설계 |
| B. 역순 | 실패 | 성공 | - | 실패 설계 |
| C. 삽입 먼저 | 실패 | 성공 | - | 실패 설계 |
| D. 재정렬 | 실패 | 실패 | - | 범위 밖 접근 |
| E. stdlib applying | 성공 | 성공 | 사용 | nil 처리 필요 |
| F. 이동+내용 갱신 | 성공 | 성공 | - | id 술어 보정 |

## 헷갈리는 점

### 1. 왜 역순 적용은 실패하는가

diff의 각 변경은 그 직전 상태를 가정한다. 역순으로 적용하면 가정이 깨진다.

예: `["a","b","c","d"]` -> `["a","c","b","e"]`
- 나열 순서: remove(3, d) -> `["a","b","c"]`, remove(1, b) -> `["a","c"]`, insert(2, b) -> `["a","c","b"]`, insert(3, e) -> `["a","c","b","e"]`
- 역순: insert(3, e) -> `["a","b","c","d","e"]` (offset 3이 "d"가 아님), 이후 불일치 누적

### 2. inferringMoves()는 무엇을 하는가

원소가 `Hashable`일 때만 사용 가능하다. 삭제와 삽입이 같은 원소면 이동으로 연결한다 (`associatedWith` 필드).

기본 Equatable은 `(2,b)`와 `(2,B)`를 다른 원소로 본다. id 술어는 같은 원소로 보고 이동으로 감지한다.

### 3. id 술어 diff는 왜 내용 변경을 무시하는가

id만 비교하므로 `(2,b)`와 `(2,B)`가 같은 원소다. 위치가 같으면 변경이 없다고 판단한다.

applying은 차이만 반영하므로 옛 내용 `(2,b)`가 유지된다.

### 4. difference.removals와 insertions는 나열 순서와 다른가

예: `["a","b","c","d"]` -> `["a","c","b","e"]`

나열 순서 (for change in difference):
- remove(3, d)
- remove(1, b)
- insert(2, b)
- insert(3, e)

difference.removals:
- remove(1, b)
- remove(3, d)

difference.insertions:
- insert(2, b)
- insert(3, e)

removals와 insertions는 offset 오름차순으로 정렬되어 있다. 나열 순서와 다르다.

전략 C (삽입 먼저)는 나열 순서에서 삽입만 골라 먼저, 삭제만 골라 나중에 적용한다. difference.insertions / difference.removals를 사용하면 순서가 달라져 실패한다.

### 5. 보정 F는 어떻게 작동하는가

1. id 술어 diff를 적용하여 순서를 맞춘다
2. 각 위치에서 id가 같은 원소를 새 값으로 교체한다

결과: 순서와 내용이 모두 목표와 일치한다.

## 경계 케이스

| 사례 | 결과 |
|------|------|
| 빈 old, new = ["a","b"] | 삽입 성공 |
| old = ["a","b","c"], 빈 new | 삭제 성공 |
| 같은 목록 | 빈 diff (count 0) |
| 중복 원소 ["x","x","y"] -> ["x","y","x","x"] | 나열 순서 성공 |
| 단일 원소 삭제/삽입 | 성공 |
| 큰 목록 (100개 역순) | 나열 순서 성공 |

## 한계

### Swift 버전 의존성

- Swift 6.0 이상 필요 (swift-tools-version: 6.0)
- Language mode v6 사용 (.swiftLanguageMode(.v6))
- Swift 6 동시성 모델 (MainActor)

### 범위 검사

- 각 전략은 사전 범위 검사로 트랩을 방지한다
- 실제 프로덕션에서는 올바른 diff를 생성하는 것이 중요하다

### 다루지 않은 것

- ArraySlice
- 해시 충돌
- SwiftUI 애니메이션과의 연동
- React key 재조정 비교
- 시간 측정 및 성능 벤치마크

## 권장 사항

### 올바른 적용 순서

CollectionDifference를 직접 적용할 때는 나열 순서 그대로 적용한다 (전략 A).

stdlib `applying(_:)`을 사용하면 순서 처리가 자동이다 (전략 E). nil 처리가 필요하다.

### 비교 술어 선택

- 전체 Equatable: 내용 변경까지 감지한다. UI 업데이트나 저장소 갱신에 적합하다.
- id 술어: 순서 변경만 감지한다. 이동 애니메이션이나 순서 재정렬에 적합하다.

### id 술어 사용 시 내용 갱신

id 술어 diff만 적용하면 내용 변경이 반영되지 않는다. 보정 F처럼 적용 후 내용을 갱신한다.

## 확인한 툴체인 버전

```
Swift version 6.3.3 (swift-6.3.3-RELEASE)
Target: x86_64-unknown-linux-gnu
```

환경: Linux Ubuntu 24.04, x86_64

## 결론

CollectionDifference 적용 시:

1. **순서**: diff의 나열 순서 그대로 적용한다. 역순이나 재정렬은 실패한다.
2. **stdlib**: `applying(_:)`은 순서를 올바르게 처리하지만 nil 반환 가능성을 처리해야 한다.
3. **비교 술어**: 기본 Equatable은 내용 변경까지 감지하고, id 술어는 순서 변경만 감지한다.
4. **내용 갱신**: id 술어 diff는 내용 변경을 무시하므로, 적용 후 같은 id의 내용을 새 값으로 교체한다.
