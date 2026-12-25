# Swift 파일 원자적 저장·충돌/부분 쓰기 일관성

## 목적

설정 JSON·스냅샷처럼 “이전 파일이 항상 유효해야 하는” 영속화에서, 나이브 쓰기와 크래시 일관 `AtomicFileStore`를 비교한다.

1. `InPlaceFileWriter`: 목적지를 `O_WRONLY | O_CREAT | O_TRUNC`로 열고 청크 단위 기록. mid-write 실패 시 이전 유효 JSON이 잘리거나 비어 파괴된다.
2. `RemoveThenMoveWriter`: 임시 파일 작성 후 목적지를 지우고 `rename`. remove~move 창에서 실패하면 파일이 아예 없다(`ENOENT`). 목적지가 있을 때 나이브 `FileManager.moveItem`은 실패한다.
3. `FixedTempFileWriter`: 고정 `<target>.tmp`에 `O_EXCL` 없이 쓰고 실패 시 정리하지 않는다. orphan `.tmp`와 동시 writer 충돌이 남는다.
4. `AtomicFileStore` (안전 설계): 같은 부모 디렉터리의 고유 temp + `O_EXCL | O_NOFOLLOW`, `EINTR`/short write 처리, 정책적 `fsync`, `rename(2)` 원자 교체, 실패 시 temp `unlink`로 orphan 0.

이 툴체인(Swift 6.3 RELEASE, Linux x86_64)에서 관측한 분기:

- mid-write(12바이트) 후: InPlace는 `bytes=12 valid=false`, RemoveThenMove는 `exists=false`, FixedTemp는 orphan `.tmp=1`, Atomic은 이전 JSON 100% 보존·orphan 0
- concurrent reader 240 overwrite: InPlace torn/invalid JSON 수백 회, Atomic torn 0
- `.rejectSymlink`은 `symlinkNotAllowed`를 던지고 symlink·target 미변경, 생성 권한 `0o600`

내부 파일시스템 저널 구현에 대한 추측은 단정하지 않는다. 위는 관측 사실이다.

## 실행 방법

### 빌드

```bash
cd packages/swift-atomic-file-write-crash-consistency
swift build
```

### 테스트 실행

```bash
cd packages/swift-atomic-file-write-crash-consistency
swift test
```

### Demo 실행

```bash
cd packages/swift-atomic-file-write-crash-consistency
swift run AtomicFileDemo
```

### Bench 실행

```bash
cd packages/swift-atomic-file-write-crash-consistency
swift run AtomicFileBench
```

## 파일 구성

### 라이브러리 타깃: AtomicFilePersistence

**AtomicFileError.swift / Policies.swift**
- typed 에러와 `SymlinkPolicy` / `DurabilityPolicy`

**InPlaceFileWriter.swift**
- 설계 A: in-place truncate + chunk write + `failAfterBytes` 주입

**RemoveThenMoveWriter.swift**
- 설계 B: remove-then-move 창, `FileManager.moveItem` 충돌

**FixedTempFileWriter.swift**
- 설계 C: 고정 `.tmp`, orphan·동시 충돌

**AtomicFileStore.swift**
- 설계 D: `lstat` symlink 검사, 동일 디렉터리 unique temp, `fsync` 정책, `rename`, JSON 헬퍼

**POSIXSupport.swift / ProbeHelpers.swift**
- Linux/Darwin POSIX 래퍼, torn-read·권한·orphan 측정 헬퍼

### 실행 타깃: AtomicFileDemo

결정적 시나리오를 임시 디렉터리에서 돌리고 측정 숫자를 출력한다. 성공 시 `ALL_CHECKS_PASSED`.

### 실행 타깃: AtomicFileBench

4KB 페이로드 200회 쓰기의 elapsed ms·ops/sec를 InPlace / `Data.write(.atomic)` / Atomic(`.noFsync`) / Atomic(`.fsyncFileAndDirectory`)에 대해 출력한다. 실행마다 수치가 달라진다.

### 테스트 타깃: AtomicFilePersistenceTests

총 18개 테스트 (`import Testing`, `@Test`, `#expect`). mid-write 복구, empty/large write, missing parent, symlink, `0o600`, concurrent torn 0, 반복 overwrite를 포함한다.

## 테스트 결과

**환경:** Swift 6.3 (swift-6.3-RELEASE, Linux Ubuntu 24.04, x86_64)

```
✔ Test run with 18 tests in 1 suite passed after 0.028 seconds.
✔ Test run with 18 tests in 1 suite passed after 0.023 seconds.
```

모든 테스트 통과 확인 (2회 실행, 플래키 없음)

## Demo 실제 출력

**환경:** Swift 6.3 (swift-6.3-RELEASE, Linux Ubuntu 24.04, x86_64)

```
=== Swift 파일 원자적 저장·충돌/부분 쓰기 일관성 설계 비교 ===

## 1. Mid-write 실패: 이전 유효 JSON 보존 vs 손상/소실/고아 .tmp
  previousJSONBytes=63 nextJSONBytes=129 failAfterBytes=12
PASS: InPlaceFileWriter mid-write 주입 실패 (afterBytes=12)
PASS: InPlaceFileWriter: 이전 유효 JSON 파괴 (bytes=12, valid=false)
  InPlaceFileWriter after failure: bytes=12 validJSON=false
PASS: RemoveThenMoveWriter remove-후 주입 실패
PASS: RemoveThenMoveWriter: remove~move 창에서 파일 소실 (exists=false)
  RemoveThenMoveWriter after failure: exists=false
PASS: RemoveThenMoveWriter: 목적지 존재 시 FileManager.moveItem 실패, 이전 파일 유지
PASS: FixedTempFileWriter mid-write 주입 실패
PASS: FixedTempFileWriter: 실패 후 orphan .tmp 남음 (orphans=1)
PASS: FixedTempFileWriter: rename 전 실패라 목적지 이전 JSON은 유지 (valid=true)
  FixedTempFileWriter after failure: orphans=1 destinationValid=true
PASS: AtomicFileStore mid-write 주입 실패
PASS: AtomicFileStore: 이전 유효 JSON 100% 보존, orphan temp=0
  AtomicFileStore after failure: preserved=100% orphans=0

## 2. Concurrent reader/writer torn-read (200+ overwrites)
  InPlaceFileWriter torn/invalid JSON reads=337 overwrites=240
PASS: InPlaceFileWriter torn-read 측정 완료 (torn=337)
  AtomicFileStore torn/invalid JSON reads=0 overwrites=240
PASS: AtomicFileStore concurrent reader torn reads == 0 (observed=0)
PASS: InPlaceFileWriter에서 torn/invalid JSON 337회 관측 (Atomic 대비)

## 3. Symlink 거부(.rejectSymlink)와 권한 비트(0o600)
PASS: 테스트용 symlink 생성
PASS: AtomicFileStore(.rejectSymlink) → symlinkNotAllowed
PASS: symlink와 target 모두 미변경 (symlink=true, targetUnchanged=true)
  symlink rejected; linkIsSymlink=true targetUnchanged=true
PASS: 생성 파일 권한 비트 == 0o600 (observed=0o600)
  permissions observed=0o600

ALL_CHECKS_PASSED
```

InPlace torn 횟수는 스케줄 의존이라 실행마다 달라질 수 있다. Atomic torn=0과 mid-write 보존 결과는 반복 확인했다.

## 설계 비교 표

| 설계 | 쓰기 경로 | mid-write 실패 | remove/rename 창 | orphan `.tmp` | concurrent torn read |
|------|-----------|----------------|------------------|---------------|----------------------|
| A. InPlaceFileWriter | `O_TRUNC` in-place | 이전 파일 파괴 | 해당 없음 | 없음 | 관측됨(수백 회) |
| B. RemoveThenMoveWriter | remove → move | (쓰기 실패 시 temp 정리) | 파일 소실 가능 | 조건부 | — |
| C. FixedTempFileWriter | 고정 `.tmp` | 목적지는 유지 | — | 남음 | 경로 충돌 |
| D. AtomicFileStore | unique temp → `rename` | 이전 100% 보존 | 창 없음(원자 교체) | 0 | 0 |

## AtomicFileStore 정책

| 항목 | 옵션 | 기본 |
|------|------|------|
| `SymlinkPolicy` | `.rejectSymlink` / `.replaceSymlink` | `.rejectSymlink` (`lstat`) |
| `DurabilityPolicy` | `.fsyncFileAndDirectory` / `.fsyncFileOnly` / `.noFsync` | `.fsyncFileAndDirectory` |
| `permissions` | `mode_t` | `0o600` |

- 부모 디렉터리 검증 + 목적지 `lstat`(symlink 거부 시 수정 없음)
- 동일 부모에 `O_WRONLY | O_CREAT | O_EXCL | O_NOFOLLOW` unique temp (같은 FS → `rename`이 `EXDEV` 없음)
- `EINTR`/short write 루프, 주입 실패 훅, 정책적 `fsync`, `rename` 후 디렉터리 `fsync`
- `rename` 전 모든 에러 경로에서 temp `unlink` → orphan 0

## 벤치 결과

**환경:** Swift 6.3, Linux x86_64, `swift run AtomicFileBench`

이 환경 측정값이며 실행마다 다르다. 크기 순서만 참고한다.

| 대상 | 규모 | elapsed_ms | ops/sec |
|------|------|------------|---------|
| InPlaceFileWriter | 200×4KB | 7.869 | 25415.5 |
| Data.write(options: .atomic) | 200×4KB | 31.484 | 6352.4 |
| AtomicFileStore(.noFsync) | 200×4KB | 10.352 | 19319.2 |
| AtomicFileStore(.fsyncFileAndDirectory) | 200×4KB | 53.131 | 3764.3 |

## 헷갈리는 점

- `Data.write(options: .atomic)`도 temp+rename 패턴이지만, 이 패키지의 `AtomicFileStore`는 symlink 정책·권한·디렉터리 `fsync`·주입 실패 훅·orphan 보장을 명시적으로 보여 준다.
- in-place `O_TRUNC`는 open 순간 이미 이전 내용을 버린다. “쓰기 중간에만” 깨지는 것이 아니라 truncate 직후부터 유효 스냅샷이 없다.
- remove-then-move는 rename 원자성과 별개로, remove와 move 사이에 목적지가 없는 창이 생긴다.
- 같은 파일시스템 안의 `rename(2)`만 원자적 교체다. cross-device move는 `EXDEV`이므로 temp는 반드시 목적지와 같은 부모에 둔다.

## 한계

- Swift 6.3 / Linux x86_64 / Swift 6 언어 모드에서 확인했다.
- 실제 전원 차단·커널 크래시는 주입 훅·동시성 프로브로 근사한다. 디스크 컨트롤러 캐시·배터리 백업까지는 다루지 않는다.
- 네트워크 파일시스템·`O_TMPFILE`·`renameat2(RENAME_NOREPLACE)` 변형은 다루지 않는다.
- 벤치 수치는 비결정이며 회귀 기준으로 쓰지 않는다.
- InPlace torn-read 횟수는 스케줄 의존이다. Atomic torn=0만 회귀 조건으로 쓴다.

## 확인한 툴체인

```
Swift version 6.3 (swift-6.3-RELEASE)
Target: x86_64-unknown-linux-gnu
```
