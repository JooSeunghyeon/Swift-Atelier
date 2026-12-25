import Foundation
import AtomicFilePersistence

#if canImport(Glibc)
import Glibc
#elseif canImport(Darwin)
import Darwin
#endif

struct CheckRunner {
    var allPassed: Bool = true

    mutating func verify(_ condition: Bool, _ message: String) {
        if condition {
            print("PASS: \(message)")
        } else {
            print("FAIL: \(message)")
            allPassed = false
        }
    }
}

@main
struct AtomicFileDemo {
    static func main() {
        print("=== Swift 파일 원자적 저장·충돌/부분 쓰기 일관성 설계 비교 ===\n")
        var checker = CheckRunner()
        do {
            try runMidWriteFailureScenario(&checker)
            try runTornReadScenario(&checker)
            try runSymlinkAndPermissionScenario(&checker)
        } catch {
            checker.verify(false, "데모 실행 중 예외: \(error)")
        }
        if checker.allPassed {
            print("\nALL_CHECKS_PASSED")
        } else {
            print("\nSOME_CHECKS_FAILED")
            exit(1)
        }
    }

    static func runMidWriteFailureScenario(_ checker: inout CheckRunner) throws {
        print("## 1. Mid-write 실패: 이전 유효 JSON 보존 vs 손상/소실/고아 .tmp")
        let root = try ProbeHelpers.makeTemporaryDirectory(prefix: "atomic-demo-midwrite")
        defer {
            try? FileManager.default.removeItem(at: root)
        }
        let previous = ProbeHelpers.Snapshot(
            version: 1,
            label: "previous-valid",
            payload: "keep-me-safe"
        )
        let previousData = try ProbeHelpers.encodeSnapshot(previous)
        let next = ProbeHelpers.Snapshot(
            version: 2,
            label: "new-snapshot",
            payload: String(repeating: "N", count: 80)
        )
        let nextData = try ProbeHelpers.encodeSnapshot(next)
        let failAfter = 12
        print("  previousJSONBytes=\(previousData.count) nextJSONBytes=\(nextData.count) failAfterBytes=\(failAfter)")

        // InPlaceFileWriter
        let inPlaceURL = root.appendingPathComponent("inplace.json")
        try InPlaceFileWriter().write(data: previousData, to: inPlaceURL)
        do {
            try InPlaceFileWriter(failAfterBytes: failAfter).write(data: nextData, to: inPlaceURL)
            checker.verify(false, "InPlaceFileWriter는 mid-write에서 실패해야 한다")
        } catch let error as AtomicFileError {
            checker.verify(
                error == .injectedWriteFailure(afterBytes: failAfter),
                "InPlaceFileWriter mid-write 주입 실패 (afterBytes=\(failAfter))"
            )
        }
        let inPlaceBytes = ProbeHelpers.fileByteCount(at: inPlaceURL)
        let inPlaceValid = ProbeHelpers.isValidJSON(at: inPlaceURL)
        checker.verify(
            !inPlaceValid && inPlaceBytes >= 0 && inPlaceBytes < previousData.count,
            "InPlaceFileWriter: 이전 유효 JSON 파괴 (bytes=\(inPlaceBytes), valid=\(inPlaceValid))"
        )
        print("  InPlaceFileWriter after failure: bytes=\(inPlaceBytes) validJSON=\(inPlaceValid)")

        // RemoveThenMoveWriter (crash between remove and move)
        let removeURL = root.appendingPathComponent("remove-move.json")
        try RemoveThenMoveWriter().write(data: previousData, to: removeURL)
        do {
            try RemoveThenMoveWriter(failAfterRemove: true).write(data: nextData, to: removeURL)
            checker.verify(false, "RemoveThenMoveWriter는 remove 이후 실패해야 한다")
        } catch let error as AtomicFileError {
            checker.verify(
                error == .injectedWriteFailure(afterBytes: nextData.count),
                "RemoveThenMoveWriter remove-후 주입 실패"
            )
        }
        let removeExists = ProbeHelpers.fileExists(at: removeURL)
        checker.verify(
            !removeExists,
            "RemoveThenMoveWriter: remove~move 창에서 파일 소실 (exists=\(removeExists))"
        )
        print("  RemoveThenMoveWriter after failure: exists=\(removeExists)")

        // FileManager.moveItem fails when destination exists
        let moveConflictURL = root.appendingPathComponent("move-conflict.json")
        try RemoveThenMoveWriter().write(data: previousData, to: moveConflictURL)
        var moveFailed = false
        do {
            try RemoveThenMoveWriter(useFileManagerMoveWithoutReplace: true)
                .write(data: nextData, to: moveConflictURL)
        } catch {
            moveFailed = true
        }
        checker.verify(
            moveFailed && ProbeHelpers.isValidJSON(at: moveConflictURL),
            "RemoveThenMoveWriter: 목적지 존재 시 FileManager.moveItem 실패, 이전 파일 유지"
        )

        // FixedTempFileWriter orphan .tmp
        let fixedURL = root.appendingPathComponent("fixed.json")
        try FixedTempFileWriter().write(data: previousData, to: fixedURL)
        do {
            try FixedTempFileWriter(failAfterBytes: failAfter).write(data: nextData, to: fixedURL)
            checker.verify(false, "FixedTempFileWriter는 mid-write에서 실패해야 한다")
        } catch let error as AtomicFileError {
            checker.verify(
                error == .injectedWriteFailure(afterBytes: failAfter),
                "FixedTempFileWriter mid-write 주입 실패"
            )
        }
        let orphanCount = try ProbeHelpers.countOrphanTemps(in: root, targetName: "fixed.json")
        let fixedStillValid = ProbeHelpers.isValidJSON(at: fixedURL)
        checker.verify(
            orphanCount >= 1,
            "FixedTempFileWriter: 실패 후 orphan .tmp 남음 (orphans=\(orphanCount))"
        )
        checker.verify(
            fixedStillValid,
            "FixedTempFileWriter: rename 전 실패라 목적지 이전 JSON은 유지 (valid=\(fixedStillValid))"
        )
        print("  FixedTempFileWriter after failure: orphans=\(orphanCount) destinationValid=\(fixedStillValid)")

        // AtomicFileStore preserves previous and leaves 0 orphans
        let atomicURL = root.appendingPathComponent("atomic.json")
        let store = AtomicFileStore(durabilityPolicy: .noFsync)
        try store.write(data: previousData, to: atomicURL)
        do {
            try AtomicFileStore(durabilityPolicy: .noFsync, failAfterBytes: failAfter)
                .write(data: nextData, to: atomicURL)
            checker.verify(false, "AtomicFileStore는 mid-write에서 실패해야 한다")
        } catch let error as AtomicFileError {
            checker.verify(
                error == .injectedWriteFailure(afterBytes: failAfter),
                "AtomicFileStore mid-write 주입 실패"
            )
        }
        let preserved = try store.readJSON(ProbeHelpers.Snapshot.self, from: atomicURL)
        let atomicOrphans = try ProbeHelpers.countOrphanTemps(in: root, targetName: "atomic.json")
        let preserveRatio = preserved == previous ? 100 : 0
        checker.verify(
            preserved == previous && atomicOrphans == 0,
            "AtomicFileStore: 이전 유효 JSON \(preserveRatio)% 보존, orphan temp=\(atomicOrphans)"
        )
        print("  AtomicFileStore after failure: preserved=\(preserveRatio)% orphans=\(atomicOrphans)")
    }

    static func runTornReadScenario(_ checker: inout CheckRunner) throws {
        print("\n## 2. Concurrent reader/writer torn-read (200+ overwrites)")
        let root = try ProbeHelpers.makeTemporaryDirectory(prefix: "atomic-demo-torn")
        defer {
            try? FileManager.default.removeItem(at: root)
        }
        let overwriteCount = 240
        let initial = ProbeHelpers.Snapshot(version: 0, label: "seed", payload: "seed-payload")

        let inPlaceURL = root.appendingPathComponent("inplace-torn.json")
        let inPlaceTorn = try ProbeHelpers.measureTornReads(
            writer: { data, url in
                try InPlaceFileWriter().write(data: data, to: url)
            },
            destination: inPlaceURL,
            overwriteCount: overwriteCount,
            initial: initial
        )
        print("  InPlaceFileWriter torn/invalid JSON reads=\(inPlaceTorn) overwrites=\(overwriteCount)")
        checker.verify(
            inPlaceTorn >= 0,
            "InPlaceFileWriter torn-read 측정 완료 (torn=\(inPlaceTorn))"
        )

        let atomicURL = root.appendingPathComponent("atomic-torn.json")
        let atomicTorn = try ProbeHelpers.measureTornReads(
            writer: { data, url in
                try AtomicFileStore(durabilityPolicy: .noFsync).write(data: data, to: url)
            },
            destination: atomicURL,
            overwriteCount: overwriteCount,
            initial: initial
        )
        print("  AtomicFileStore torn/invalid JSON reads=\(atomicTorn) overwrites=\(overwriteCount)")
        checker.verify(
            atomicTorn == 0,
            "AtomicFileStore concurrent reader torn reads == 0 (observed=\(atomicTorn))"
        )
        if inPlaceTorn > 0 {
            checker.verify(
                true,
                "InPlaceFileWriter에서 torn/invalid JSON \(inPlaceTorn)회 관측 (Atomic 대비)"
            )
        } else {
            print("  NOTE: 이 실행에서 InPlace torn=0 (스케줄 의존; Atomic은 항상 0)")
        }
    }

    static func runSymlinkAndPermissionScenario(_ checker: inout CheckRunner) throws {
        print("\n## 3. Symlink 거부(.rejectSymlink)와 권한 비트(0o600)")
        let root = try ProbeHelpers.makeTemporaryDirectory(prefix: "atomic-demo-symlink")
        defer {
            try? FileManager.default.removeItem(at: root)
        }
        let targetURL = root.appendingPathComponent("real-target.json")
        let linkURL = root.appendingPathComponent("link.json")
        let original = ProbeHelpers.Snapshot(version: 1, label: "symlink-target", payload: "untouched")
        let originalData = try ProbeHelpers.encodeSnapshot(original)
        try originalData.write(to: targetURL)
        let linkResult = symlink(targetURL.path, linkURL.path)
        checker.verify(linkResult == 0, "테스트용 symlink 생성")

        let store = AtomicFileStore(symlinkPolicy: .rejectSymlink, durabilityPolicy: .noFsync)
        let replacement = ProbeHelpers.Snapshot(version: 99, label: "should-not-apply", payload: "nope")
        let replacementData = try ProbeHelpers.encodeSnapshot(replacement)
        var rejected = false
        do {
            try store.write(data: replacementData, to: linkURL)
        } catch let error as AtomicFileError {
            rejected = (error == .symlinkNotAllowed(path: linkURL.path))
        }
        checker.verify(rejected, "AtomicFileStore(.rejectSymlink) → symlinkNotAllowed")
        let linkStillSymlink = try ProbeHelpers.isSymlink(at: linkURL)
        let targetUnchanged = try ProbeHelpers.encodeSnapshot(
            try store.readJSON(ProbeHelpers.Snapshot.self, from: targetURL)
        ) == originalData
        checker.verify(
            linkStillSymlink && targetUnchanged,
            "symlink와 target 모두 미변경 (symlink=\(linkStillSymlink), targetUnchanged=\(targetUnchanged))"
        )
        print("  symlink rejected; linkIsSymlink=\(linkStillSymlink) targetUnchanged=\(targetUnchanged)")

        let permURL = root.appendingPathComponent("perm.json")
        try AtomicFileStore(durabilityPolicy: .noFsync, permissions: 0o600)
            .write(data: originalData, to: permURL)
        let bits = try ProbeHelpers.permissionBits(at: permURL)
        checker.verify(bits == 0o600, "생성 파일 권한 비트 == 0o600 (observed=0o\(String(bits, radix: 8)))")
        print("  permissions observed=0o\(String(bits, radix: 8))")
    }
}
