# Swift substring 검색: 겹침 누락·UTF-8 경계·KMP Character 설계 비교

## 목적

노트에서 키워드를 강조하거나 등장 횟수를 셀 때, 나이브 재시작 검색과 바이트 스캔이 깨지는 지점을 Character 단위 KMP와 비교한다.

1. `NaiveRestartSearch`: Foundation `range(of:)`를 반복하고 매치 **끝**부터 이어 검색한다. 겹치는 등장(`aaaa`/`aa`, `abababa`/`aba`)을 놓친다. 빈 패턴은 Foundation이 0건, `unguardedInfiniteRisk`는 진행 없이 무한 루프 위험이 있어 iteration cap으로만 관찰한다.
2. `ByteLevelSearch`: UTF-8 바이트 brute-force O(n·m). grapheme 내부를 쪼개는 매치(분해 `café`의 `e`, combining acute, ZWJ/국기)와 이차 최악 비교 횟수를 보인다. 바이트 오프셋 ≠ Character 오프셋.
3. `KMPCharacterSearch`: `[Character]` 위 Knuth–Morris–Pratt. grapheme을 쪼개지 않고 겹침 매치를 O(n+m)으로 반환한다. failure table 공개, 빈 패턴은 `emptyPattern` throw, non-overlapping 옵션은 ASCII에서 Naive 카운트와 일치한다.

이 툴체인에서 관측한 분기:

- `aaaa`/`aa`: Naive `[0,2]`(2) vs KMP overlapping `[0,1,2]`(3)
- `abababa`/`aba`: Naive `[0,4]` vs KMP `[0,2,4]`
- Foundation 빈 패턴: 0건. unguarded cap=8 → matches=8, `stoppedByCap=true`
- 분해 `cafe\u{301}`에서 ByteLevel `"e"` → byte 3, `splitsCharacter=true`; KMP `"e"` → 0건, KMP `"é"` → character 3
- failure(`ababaca`)=`[0,0,1,2,3,0,1]`; KMP 최악 n=2001 비교 3951 ≤ 2n=4002
- Hangul `한` == jamo 정규화: ByteLevel 0건, KMP offset 0

## 실행 방법

### 빌드

```bash
cd packages/swift-substring-search-overlap-kmp-boundary
swift build
```

### 테스트 실행

```bash
cd packages/swift-substring-search-overlap-kmp-boundary
swift test
```

### Demo 실행

```bash
cd packages/swift-substring-search-overlap-kmp-boundary
swift run -c release SubstringSearchDemo
```

### Bench 실행

```bash
cd packages/swift-substring-search-overlap-kmp-boundary
swift run -c release SubstringSearchBench
```

## 파일 구성

### 라이브러리 타깃: SubstringSearchDesign

**NaiveRestartSearch.swift**
- 설계 A: `range(of:)` 재시작, 겹침 누락, 빈 패턴 정책 4종

**ByteLevelSearch.swift**
- 설계 B: UTF-8 brute-force, grapheme split 판정, 이차 최악 헬퍼

**KMPCharacterSearch.swift**
- 설계 C: Character KMP, failure table, overlapping/non-overlapping, 비교 카운터

**BruteForceCharacterSearch.swift / SeededRNG.swift / Scenarios.swift / SearchTypes.swift**
- 교차검증 오라클, 결정적 RNG, 공용 픽스처, 결과 타입

### 실행 타깃: SubstringSearchDemo

고정 입력으로 A/B/C 카운트·오프셋·비교 횟수를 출력한다. 성공 시 `ALL_CHECKS_PASSED`.

### 실행 타깃: SubstringSearchBench

release 모드에서 size 10_000·100_000 worst/random에 대해 ms와 comparison count를 출력한다. ms는 머신 의존, comparison은 결정적이다.

### 테스트 타깃: SubstringSearchDesignTests

총 25개 테스트 (`import Testing`, `@Test`, `#expect`). A 실패, B Unicode/이차, C 보장·failure table·2n 경계·시드 교차검증을 포함한다.

## 테스트 결과

**환경:** Swift 6.3 (swift-6.3-RELEASE, Linux Ubuntu 24.04, x86_64)

```
✔ Test run with 25 tests in 1 suite passed after 0.003 seconds.
✔ Test run with 25 tests in 1 suite passed after 0.003 seconds.
```

## Demo 실제 출력

**환경:** 동일, `swift run -c release SubstringSearchDemo`

```
=== Swift substring search: naive restart / UTF-8 / KMP Character ===

## 1. Overlap miss — NaiveRestart vs KMP
aaaa/aa Naive offsets=[0, 2] count=2
aaaa/aa KMP overlapping offsets=[0, 1, 2] count=3
aaaa/aa KMP non-overlapping offsets=[0, 2] count=2
abababa/aba Naive offsets=[0, 4] count=2
abababa/aba KMP offsets=[0, 2, 4] count=3

## 2. Empty pattern policy
Foundation range(of:"") via Naive policy count=0
unguarded empty risk matches=8 stoppedByCap=true

## 3. Unicode boundary — ByteLevel splits Character
decomposed utf8=[99, 97, 102, 101, 204, 129]
ByteLevel 'e' offsets=[3] splits=[true]
KMP 'e' offsets=[]
KMP é offsets=[3]
ByteLevel combining acute offsets=[4] splits=[true]
ByteLevel man in ZWJ family offsets=[0] splits=[true] textChars=1 textBytes=18

## 4. Failure table + linear vs quadratic comparisons
failure(ababaca)=[0, 0, 1, 2, 3, 0, 1]
ByteLevel worst textA=200 patternA=50 comparisons=7701
KMP worst n=2001 m=51 comparisons=3951 bound=4002

## 5. Hangul syllable vs jamo canonical equivalence
ByteLevel matches=0 / KMP offsets=[0]

ALL_CHECKS_PASSED
```

## Bench 실제 출력

**환경:** 동일, `swift run -c release SubstringSearchBench` (ms는 머신 의존)

```
## size=10000
worst ByteLevel:  1.236 ms  comparisons=645840 matches=1
worst KMP:        0.184 ms  comparisons=19935 matches=1
random ByteLevel: 0.585 ms  comparisons=10415 matches=0
random KMP:       0.174 ms  comparisons=10412 matches=0
random Naive:     0.136 ms  matches=0

## size=100000
worst ByteLevel:  11.980 ms  comparisons=6495840 matches=1
worst KMP:        2.116 ms  comparisons=199935 matches=1
random ByteLevel: 5.840 ms  comparisons=103938 matches=0
random KMP:       2.032 ms  comparisons=103810 matches=0
random Naive:     1.071 ms  matches=0
```

## 설계 비교 표

| 설계 | 단위 | 겹침 | 빈 패턴 | Unicode 경계 | 최악 비교 |
|------|------|------|---------|--------------|-----------|
| NaiveRestartSearch | Foundation/Character range | 끝에서 재시작 → 누락 | Foundation 0 / unguarded 무한 위험(cap) / throw | grapheme 단위(분할 없음) | range 구현 의존 |
| ByteLevelSearch | UTF-8 bytes | 시작+1 스캔(바이트 겹침) | [] | grapheme 분할 가능 | O(n·m) (예: 6_495_840 @ n≈1e5) |
| KMPCharacterSearch | Character | overlapping 기본 | throw `emptyPattern` | 분할 없음, 정규 등가 존중 | ≤ 2n (예: 199_935 @ n=1e5) |
