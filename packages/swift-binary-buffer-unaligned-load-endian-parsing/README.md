# Swift UnsafeRawBufferPointer 비정렬 로드·엔디안·Data 슬라이스 바이너리 파싱

## 목적

바이너리 프레임(1바이트 tag + 오프셋 1의 4바이트 `UInt32` 길이 + 오프셋 5의 8바이트 `UInt64` sequence + payload)을 파싱할 때 다음을 비교한다.

1. 비정렬 `UnsafeRawBufferPointer.load(fromByteOffset:as:)` 런타임 트랩 vs `loadUnaligned(fromByteOffset:as:)`
2. 호스트 엔디안 raw `loadUnaligned` vs 네트워크 big-endian (`UInt32(bigEndian:)` / 수동 bit-shift)
3. `Data` 슬라이스의 비-0 `startIndex` vs `withUnsafeBytes`의 0-based `UnsafeRawBufferPointer`
4. Level 5 설계: Naive `load` / Direct `loadUnaligned` / 경계 검사 `BinaryFrameReader` / bit-shift 조립

이 툴체인(Swift 6.3 RELEASE, Linux x86_64)에서 관측한 분기:

- 오프셋 1에서 `load(as: UInt32.self)`: `Fatal error: load from misaligned raw pointer` 후 비정상 종료(셸 exit 132 / `Process.terminationStatus` 4)
- 같은 오프셋에서 `loadUnaligned`: exit 0, 호스트 raw `65536`, `UInt32(bigEndian:)` 적용 시 `256`
- `packet.dropFirst(3)` 슬라이스: `startIndex == 3`이지만 `withUnsafeBytes`의 raw는 0-based

내부 런타임 구현에 대한 추측은 단정하지 않는다. 위는 관측 사실이다.

## 실행 방법

### 빌드

```bash
cd packages/swift-binary-buffer-unaligned-load-endian-parsing
swift build
```

### 테스트 실행

```bash
cd packages/swift-binary-buffer-unaligned-load-endian-parsing
swift test
```

### Demo 실행

```bash
cd packages/swift-binary-buffer-unaligned-load-endian-parsing
swift run BinaryParsingDemo
```

### Bench 실행

```bash
cd packages/swift-binary-buffer-unaligned-load-endian-parsing
swift run -c release BinaryParsingBench
```

### Alignment Probe (자식 프로세스용)

```bash
cd packages/swift-binary-buffer-unaligned-load-endian-parsing
swift run BinaryAlignmentProbe load          # 비정렬 load → 트랩
swift run BinaryAlignmentProbe loadUnaligned # exit 0
```

## 파일 구성

### 라이브러리 타깃: BinaryBufferParsing

**BinaryFrame.swift / BinaryParseError.swift**
- 프레임 모델과 typed 에러: `truncatedHeader`, `truncatedPayload`, `trailingBytes`, `unsupportedTag`, `payloadLengthOverflow`

**FrameFixtures.swift**
- 네트워크 바이트 오더로 프레임을 인코딩하는 헬퍼

**EndianObservation.swift**
- `[0x00, 0x00, 0x01, 0x00]`에 대해 raw host / `UInt32(bigEndian:)` / bit-shift 조립을 비교

**SliceIndexObservation.swift**
- `Data` 슬라이스 `startIndex` vs `withUnsafeBytes` 0-based 관측, 잘못된 offset 버그·OOB

**NaiveAlignedLoader.swift**
- 설계 A: `load(fromByteOffset:as:)` + 호스트 엔디안, 경계 검사 없음(프로브에서만 호출)

**DirectUnalignedLoader.swift**
- 설계 B: `loadUnaligned` + `UInt32/UInt64(bigEndian:)` + 수동 오프셋

**BinaryCursor.swift / BinaryFrameReader.swift**
- 설계 C: 오프셋 추적, 잔여 바이트·정수 오버플로 검사, typed 에러

**BitShiftAssembler.swift**
- 설계 D: 같은 커서 경로에서 명시적 big-endian bit-shift 조립

**ProbeRunner.swift**
- `BinaryAlignmentProbe`를 `Foundation.Process`로 실행해 테스트/데모 프로세스를 보호

### 실행 타깃: BinaryAlignmentProbe

`load` / `loadUnaligned` 모드만 수행한다. 테스트와 데모가 서브프로세스로 호출한다.

### 실행 타깃: BinaryParsingDemo

정렬 트랩, 엔디안, 슬라이스 인덱스, 설계 B/C/D, 경계 오류를 검증하고 `ALL_CHECKS_PASSED`를 출력한다.

### 실행 타깃: BinaryParsingBench

`ContinuousClock`으로 loadUnaligned / bit-shift / Direct 파서를 여러 회 측정해 중앙값을 출력한다. 실행마다 수치가 달라진다.

### 테스트 타깃: BinaryBufferParsingTests

총 25개 테스트 (`import Testing`, `@Test`, `#expect`). misaligned load는 `Foundation.Process`로 자식 `BinaryAlignmentProbe`를 띄워 확인한다.

## 테스트 결과

**환경:** Swift 6.3 (swift-6.3-RELEASE, Linux Ubuntu 24.04, x86_64)

```
✔ Test run with 25 tests in 1 suite passed after 0.021 seconds.
```

모든 테스트 통과 확인 (3회 실행, 플래키 없음)

## Demo 실제 출력

**환경:** Swift 6.3 (swift-6.3-RELEASE, Linux Ubuntu 24.04, x86_64)

```
=== Swift UnsafeRawBufferPointer / Data 슬라이스 바이너리 파싱 설계 비교 ===

## 1. 비정렬 load 트랩 vs loadUnaligned (자식 프로세스 프로브)
PASS: load(fromByteOffset: 1) 자식 프로세스 비정상 종료 (exit 4)
PASS: loadUnaligned(fromByteOffset: 1) 자식 프로세스 exit 0
  load stderr 일부: Swift/UnsafeRawPointer.swift:449: Fatal error: load from misaligned raw pointer
  loadUnaligned stdout: LOAD_UNALIGNED_OK host=65536 network=256

## 2. 호스트 엔디안 raw loadUnaligned vs 네트워크 big-endian
PASS: 기대 네트워크 값 256
PASS: UInt32(bigEndian:)와 bit-shift 조립 모두 256
PASS: little-endian 호스트 raw loadUnaligned == 65536 (0x00010000)
  rawHost=65536 bigEndianInit=256 bitShift=256

## 3. Data 슬라이스 startIndex vs withUnsafeBytes 0-based
PASS: slice.startIndex == 3
PASS: raw는 0-based이고 raw[0] == 프레임 tag
PASS: slice.startIndex를 fromByteOffset로 넘기면 잘못된 값 (offset 3 → Optional(1024), 올바른 길이 4)
PASS: 짧은 슬라이스에서 startIndex offset은 OOB (raw.count=5)
PASS: offset 0 기반 raw에서 길이 필드 = 4

## 4. Design B Direct loadUnaligned 라운드트립
PASS: DirectUnalignedLoader 라운드트립

## 5. Design C BinaryFrameReader 경계 오류
PASS: BinaryFrameReader 유효 프레임
PASS: 빈 버퍼 → truncatedHeader
PASS: 헤더 잘림 → truncatedHeader
PASS: 페이로드 잘림 → truncatedPayload
PASS: 잔여 바이트 → trailingBytes
PASS: 잘못된 tag → unsupportedTag

## 6. Design D bit-shift와 loadUnaligned 패리티
PASS: loadUnaligned와 bit-shift 결과 동일

## 7. Design A 요약
  NaiveAlignedLoader.load(fromByteOffset:as:)는 비정렬 오프셋에서 런타임 트랩
  (섹션 1 자식 프로세스에서 관측). 엔디안 변환·경계 검사 없음.

ALL_CHECKS_PASSED
```

동일 출력이 반복되었고 md5는 `297a5afb7ffa3e0cd34ec7a14deefe97`로 같았다.

## 실제 재현 결과 표

### 1. 비정렬 load vs loadUnaligned (자식 프로세스)

| 모드 | 오프셋 | 결과 |
|------|--------|------|
| `load(as: UInt32.self)` | 1 | Fatal error: load from misaligned raw pointer, 비정상 종료 |
| `loadUnaligned(as: UInt32.self)` | 1 | exit 0, host=65536, network=`UInt32(bigEndian:)`=256 |

### 2. 네트워크 big-endian 길이 `[0x00, 0x00, 0x01, 0x00]`

| 해석 | little-endian x86_64 관측값 |
|------|------------------------------|
| raw `loadUnaligned` | 65536 (`0x00010000`) |
| `UInt32(bigEndian: raw)` | 256 |
| bit-shift `(b0<<24)\|(b1<<16)\|(b2<<8)\|b3` | 256 |

### 3. Data 슬라이스 인덱스

| 접근 | 관측 |
|------|------|
| `slice.startIndex` (`dropFirst(3)`) | 3 |
| `withUnsafeBytes` `raw.count` / `raw[0]` | 슬라이스 길이 / 프레임 tag |
| `loadUnaligned(fromByteOffset: slice.startIndex)` | 잘못된 값 또는 OOB |
| `loadUnaligned(fromByteOffset: 1)` inside raw | 올바른 네트워크 길이 |

## 설계 비교 표

| 설계 | 정렬 | 엔디안 | 경계 검사 | 실패 모드 |
|------|------|--------|-----------|-----------|
| A. NaiveAlignedLoader | `load` (정렬 가정) | 호스트 | 없음 | 비정렬 오프셋에서 런타임 트랩 |
| B. DirectUnalignedLoader | `loadUnaligned` | `bigEndian:` | 최소 크기 | typed 에러 |
| C. BinaryFrameReader | `loadUnaligned` | `bigEndian:` | 커서 + 오버플로 검사 | typed 에러 |
| D. BitShiftAssembler | 바이트 조립 | 명시적 BE shift | C와 동일 | typed 에러 |

## 벤치 결과

**환경:** Swift 6.3, Linux x86_64, `swift run -c release BinaryParsingBench`

이 환경 측정값이며 실행마다 다르다. 크기 순서만 참고한다.

| 대상 | 규모 | 5회 중앙값 (이 환경) |
|------|------|----------------------|
| BinaryFrameReader loadUnaligned | 50000회 | 0.002939 s |
| BitShiftAssembler | 50000회 | 0.002913 s |
| DirectUnalignedLoader | 50000회 | 0.001703 s |

## 헷갈리는 점

- x86_64 하드웨어는 비정렬 정수 로드를 허용하는 경우가 많지만, Swift `load(fromByteOffset:as:)`는 정렬을 요구하며 이 툴체인에서는 명시적 Fatal error로 트랩한다. 비정렬 필드에는 `loadUnaligned`를 쓴다.
- 네트워크 패킷의 멀티바이트 정수는 big-endian이다. little-endian 호스트에서 raw `loadUnaligned` 값에 `UInt32(bigEndian:)` / `UInt64(bigEndian:)`를 적용하거나 바이트를 직접 조립한다.
- `Data` 슬라이스의 `startIndex`는 원본 기준일 수 있다. `withUnsafeBytes`로 얻은 버퍼는 항상 0-based이므로 `slice.startIndex`를 `fromByteOffset`에 넣으면 안 된다.

## 한계

- Swift 6.3 / Linux x86_64 / Swift 6 언어 모드에서 확인했다.
- big-endian 호스트에서의 raw 값은 이 환경에서 관측하지 않았다(조건부 기대값만 둠).
- 스트리밍·부분 읽기 재개, 압축·암호화 프레이밍, 제로카피 payload 슬라이스 수명은 다루지 않는다.
- 벤치 수치는 비결정이며 회귀 기준으로 쓰지 않는다.
- 64비트 `Int`에서는 `UInt32` 페이로드 길이만으로 `payloadLengthOverflow`가 나지 않는다. 오버플로 경로는 `checkedAdd`·음수 require로 검증한다.

## 확인한 툴체인

```
Swift version 6.3 (swift-6.3-RELEASE)
Target: x86_64-unknown-linux-gnu
```
