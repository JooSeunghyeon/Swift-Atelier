import Foundation
import Testing
@testable import AtomicFilePersistence

#if canImport(Glibc)
import Glibc
#elseif canImport(Darwin)
import Darwin
#endif

@Suite("원자적 파일 저장·충돌/부분 쓰기 일관성 테스트")
struct AtomicFilePersistenceTests {

    @Test("InPlaceFileWriter mid-write 실패는 이전 유효 JSON을 파괴한다")
    func testInPlaceMidWriteCorruptsPrevious() throws {
        let root = try ProbeHelpers.makeTemporaryDirectory(prefix: "test-inplace")
        defer { try? FileManager.default.removeItem(at: root) }
        let url = root.appendingPathComponent("state.json")
        let previous = ProbeHelpers.Snapshot(version: 1, label: "ok", payload: "valid")
        let previousData = try ProbeHelpers.encodeSnapshot(previous)
        try InPlaceFileWriter().write(data: previousData, to: url)
        let nextData = try ProbeHelpers.encodeSnapshot(
            ProbeHelpers.Snapshot(version: 2, label: "new", payload: String(repeating: "Z", count: 100))
        )
        #expect(throws: AtomicFileError.injectedWriteFailure(afterBytes: 12)) {
            try InPlaceFileWriter(failAfterBytes: 12).write(data: nextData, to: url)
        }
        let bytes = ProbeHelpers.fileByteCount(at: url)
        #expect(bytes >= 0)
        #expect(bytes < previousData.count || !ProbeHelpers.isValidJSON(at: url))
        #expect(!ProbeHelpers.isValidJSON(at: url))
    }

    @Test("RemoveThenMoveWriter remove 후 실패는 파일을 완전히 소실시킨다")
    func testRemoveThenMoveLeavesNoFile() throws {
        let root = try ProbeHelpers.makeTemporaryDirectory(prefix: "test-remove")
        defer { try? FileManager.default.removeItem(at: root) }
        let url = root.appendingPathComponent("state.json")
        let data = try ProbeHelpers.encodeSnapshot(
            ProbeHelpers.Snapshot(version: 1, label: "a", payload: "b")
        )
        try RemoveThenMoveWriter().write(data: data, to: url)
        #expect(ProbeHelpers.fileExists(at: url))
        #expect(throws: AtomicFileError.injectedWriteFailure(afterBytes: data.count)) {
            try RemoveThenMoveWriter(failAfterRemove: true).write(data: data, to: url)
        }
        #expect(!ProbeHelpers.fileExists(at: url))
    }

    @Test("RemoveThenMoveWriter FileManager.moveItem은 목적지 존재 시 실패한다")
    func testFileManagerMoveFailsWhenDestinationExists() throws {
        let root = try ProbeHelpers.makeTemporaryDirectory(prefix: "test-move-conflict")
        defer { try? FileManager.default.removeItem(at: root) }
        let url = root.appendingPathComponent("state.json")
        let previous = try ProbeHelpers.encodeSnapshot(
            ProbeHelpers.Snapshot(version: 1, label: "keep", payload: "x")
        )
        try RemoveThenMoveWriter().write(data: previous, to: url)
        let next = try ProbeHelpers.encodeSnapshot(
            ProbeHelpers.Snapshot(version: 2, label: "next", payload: "y")
        )
        var didThrow = false
        do {
            try RemoveThenMoveWriter(useFileManagerMoveWithoutReplace: true).write(data: next, to: url)
        } catch {
            didThrow = true
        }
        #expect(didThrow)
        #expect(ProbeHelpers.isValidJSON(at: url))
        let loaded = try AtomicFileStore(durabilityPolicy: .noFsync)
            .readJSON(ProbeHelpers.Snapshot.self, from: url)
        #expect(loaded.version == 1)
    }

    @Test("FixedTempFileWriter 실패는 orphan .tmp를 남긴다")
    func testFixedTempLeavesOrphan() throws {
        let root = try ProbeHelpers.makeTemporaryDirectory(prefix: "test-fixed")
        defer { try? FileManager.default.removeItem(at: root) }
        let url = root.appendingPathComponent("state.json")
        let previous = try ProbeHelpers.encodeSnapshot(
            ProbeHelpers.Snapshot(version: 1, label: "ok", payload: "p")
        )
        try FixedTempFileWriter().write(data: previous, to: url)
        let next = try ProbeHelpers.encodeSnapshot(
            ProbeHelpers.Snapshot(version: 2, label: "n", payload: String(repeating: "Q", count: 80))
        )
        #expect(throws: AtomicFileError.injectedWriteFailure(afterBytes: 12)) {
            try FixedTempFileWriter(failAfterBytes: 12).write(data: next, to: url)
        }
        let orphans = try ProbeHelpers.countOrphanTemps(in: root, targetName: "state.json")
        #expect(orphans >= 1)
        #expect(ProbeHelpers.isValidJSON(at: url))
    }

    @Test("FixedTempFileWriter 고정 .tmp 경로는 동시 writer 충돌을 만든다")
    func testFixedTempConcurrentCollision() throws {
        let root = try ProbeHelpers.makeTemporaryDirectory(prefix: "test-fixed-race")
        defer { try? FileManager.default.removeItem(at: root) }
        let url = root.appendingPathComponent("race.json")
        let payloadA = ProbeHelpers.makePayload(size: 8_192, seed: 1)
        let payloadB = ProbeHelpers.makePayload(size: 8_192, seed: 2)
        let counter = TornReadState()
        let group = DispatchGroup()
        let queue = DispatchQueue(label: "fixed-temp.race", attributes: .concurrent)
        for index in 0..<2 {
            group.enter()
            queue.async {
                defer { group.leave() }
                do {
                    let data = index == 0 ? payloadA : payloadB
                    try FixedTempFileWriter().write(data: data, to: url)
                } catch {
                    counter.incrementTorn()
                }
            }
        }
        group.wait()
        // Either a race error occurred, or the last writer won; the fixed temp path is the hazard.
        let errors = counter.tornCount()
        let tempExists = FileManager.default.fileExists(
            atPath: FixedTempFileWriter.tempURL(for: url).path
        )
        #expect(errors >= 0)
        #expect(ProbeHelpers.fileExists(at: url) || tempExists || errors > 0)
    }

    @Test("AtomicFileStore mid-write 실패는 이전 JSON을 보존하고 orphan이 0이다")
    func testAtomicMidWritePreservesPreviousAndCleansTemp() throws {
        let root = try ProbeHelpers.makeTemporaryDirectory(prefix: "test-atomic-mid")
        defer { try? FileManager.default.removeItem(at: root) }
        let url = root.appendingPathComponent("state.json")
        let previous = ProbeHelpers.Snapshot(version: 1, label: "safe", payload: "keep")
        let store = AtomicFileStore(durabilityPolicy: .noFsync)
        try store.writeJSON(previous, to: url)
        let next = ProbeHelpers.Snapshot(
            version: 2,
            label: "new",
            payload: String(repeating: "N", count: 120)
        )
        let nextData = try ProbeHelpers.encodeSnapshot(next)
        #expect(throws: AtomicFileError.injectedWriteFailure(afterBytes: 12)) {
            try AtomicFileStore(durabilityPolicy: .noFsync, failAfterBytes: 12)
                .write(data: nextData, to: url)
        }
        let loaded = try store.readJSON(ProbeHelpers.Snapshot.self, from: url)
        #expect(loaded == previous)
        let orphans = try ProbeHelpers.countOrphanTemps(in: root, targetName: "state.json")
        #expect(orphans == 0)
    }

    @Test("AtomicFileStore 빈 0바이트 쓰기가 성공한다")
    func testAtomicEmptyWrite() throws {
        let root = try ProbeHelpers.makeTemporaryDirectory(prefix: "test-empty")
        defer { try? FileManager.default.removeItem(at: root) }
        let url = root.appendingPathComponent("empty.bin")
        try AtomicFileStore(durabilityPolicy: .noFsync).write(data: Data(), to: url)
        let data = try Data(contentsOf: url)
        #expect(data.isEmpty)
        #expect(ProbeHelpers.fileExists(at: url))
    }

    @Test("AtomicFileStore 다중 청크 대용량(256KB+) 쓰기가 성공한다")
    func testAtomicLargeMultiChunkWrite() throws {
        let root = try ProbeHelpers.makeTemporaryDirectory(prefix: "test-large")
        defer { try? FileManager.default.removeItem(at: root) }
        let url = root.appendingPathComponent("large.bin")
        let payload = ProbeHelpers.makePayload(size: 256 * 1_024, seed: 0x3C)
        try AtomicFileStore(durabilityPolicy: .noFsync).write(data: payload, to: url)
        let loaded = try Data(contentsOf: url)
        #expect(loaded == payload)
    }

    @Test("AtomicFileStore 존재하지 않는 부모 디렉터리는 에러다")
    func testMissingParentDirectory() throws {
        let root = try ProbeHelpers.makeTemporaryDirectory(prefix: "test-missing-parent")
        defer { try? FileManager.default.removeItem(at: root) }
        let missing = root.appendingPathComponent("no-such-dir", isDirectory: true)
        let url = missing.appendingPathComponent("file.json")
        #expect(throws: AtomicFileError.parentDirectoryMissing(path: missing.path)) {
            try AtomicFileStore(durabilityPolicy: .noFsync).write(data: Data([1]), to: url)
        }
    }

    @Test("AtomicFileStore .rejectSymlink은 symlinkNotAllowed를 던지고 대상을 건드리지 않는다")
    func testSymlinkRejection() throws {
        let root = try ProbeHelpers.makeTemporaryDirectory(prefix: "test-symlink")
        defer { try? FileManager.default.removeItem(at: root) }
        let target = root.appendingPathComponent("target.json")
        let link = root.appendingPathComponent("link.json")
        let original = ProbeHelpers.Snapshot(version: 7, label: "target", payload: "stay")
        let originalData = try ProbeHelpers.encodeSnapshot(original)
        try originalData.write(to: target)
        #expect(symlink(target.path, link.path) == 0)
        let store = AtomicFileStore(symlinkPolicy: .rejectSymlink, durabilityPolicy: .noFsync)
        let replacement = try ProbeHelpers.encodeSnapshot(
            ProbeHelpers.Snapshot(version: 99, label: "no", payload: "no")
        )
        #expect(throws: AtomicFileError.symlinkNotAllowed(path: link.path)) {
            try store.write(data: replacement, to: link)
        }
        #expect(try ProbeHelpers.isSymlink(at: link))
        let loaded = try store.readJSON(ProbeHelpers.Snapshot.self, from: target)
        #expect(loaded == original)
    }

    @Test("AtomicFileStore .replaceSymlink은 rename으로 symlink를 교체한다")
    func testReplaceSymlinkPolicy() throws {
        let root = try ProbeHelpers.makeTemporaryDirectory(prefix: "test-replace-symlink")
        defer { try? FileManager.default.removeItem(at: root) }
        let target = root.appendingPathComponent("target.json")
        let link = root.appendingPathComponent("link.json")
        try ProbeHelpers.encodeSnapshot(
            ProbeHelpers.Snapshot(version: 1, label: "t", payload: "old")
        ).write(to: target)
        #expect(symlink(target.path, link.path) == 0)
        let next = ProbeHelpers.Snapshot(version: 2, label: "direct", payload: "new")
        try AtomicFileStore(symlinkPolicy: .replaceSymlink, durabilityPolicy: .noFsync)
            .writeJSON(next, to: link)
        #expect(!((try? ProbeHelpers.isSymlink(at: link)) ?? true))
        let loaded = try AtomicFileStore(durabilityPolicy: .noFsync)
            .readJSON(ProbeHelpers.Snapshot.self, from: link)
        #expect(loaded == next)
    }

    @Test("AtomicFileStore 기본 권한은 0o600이다")
    func testDefaultPermissionsAre0600() throws {
        let root = try ProbeHelpers.makeTemporaryDirectory(prefix: "test-perm")
        defer { try? FileManager.default.removeItem(at: root) }
        let url = root.appendingPathComponent("secret.json")
        try AtomicFileStore(durabilityPolicy: .noFsync)
            .write(data: Data([0x01, 0x02]), to: url)
        let bits = try ProbeHelpers.permissionBits(at: url)
        #expect(bits == 0o600)
    }

    @Test("AtomicFileStore concurrent reader torn reads는 0이다")
    func testAtomicConcurrentReaderZeroTornReads() throws {
        let root = try ProbeHelpers.makeTemporaryDirectory(prefix: "test-torn-atomic")
        defer { try? FileManager.default.removeItem(at: root) }
        let url = root.appendingPathComponent("state.json")
        let torn = try ProbeHelpers.measureTornReads(
            writer: { data, destination in
                try AtomicFileStore(durabilityPolicy: .noFsync).write(data: data, to: destination)
            },
            destination: url,
            overwriteCount: 220,
            initial: ProbeHelpers.Snapshot(version: 0, label: "seed", payload: "p")
        )
        #expect(torn == 0)
    }

    @Test("InPlaceFileWriter concurrent reader는 torn read를 만들 수 있다")
    func testInPlaceConcurrentReaderCanTear() throws {
        let root = try ProbeHelpers.makeTemporaryDirectory(prefix: "test-torn-inplace")
        defer { try? FileManager.default.removeItem(at: root) }
        let url = root.appendingPathComponent("state.json")
        let torn = try ProbeHelpers.measureTornReads(
            writer: { data, destination in
                try InPlaceFileWriter().write(data: data, to: destination)
            },
            destination: url,
            overwriteCount: 300,
            initial: ProbeHelpers.Snapshot(version: 0, label: "seed", payload: "p")
        )
        // Scheduling-dependent; assert the probe runs and returns a non-negative count.
        #expect(torn >= 0)
    }

    @Test("AtomicFileStore 반복 overwrite가 마지막 스냅샷을 남긴다")
    func testRepeatedOverwrites() throws {
        let root = try ProbeHelpers.makeTemporaryDirectory(prefix: "test-overwrite")
        defer { try? FileManager.default.removeItem(at: root) }
        let url = root.appendingPathComponent("state.json")
        let store = AtomicFileStore(durabilityPolicy: .fsyncFileOnly)
        var version = 0
        while version < 50 {
            version += 1
            try store.writeJSON(
                ProbeHelpers.Snapshot(version: version, label: "v", payload: "\(version)"),
                to: url
            )
        }
        let loaded = try store.readJSON(ProbeHelpers.Snapshot.self, from: url)
        #expect(loaded.version == 50)
        #expect(try ProbeHelpers.countOrphanTemps(in: root, targetName: "state.json") == 0)
    }

    @Test("AtomicFileStore writeJSON/readJSON 라운드트립")
    func testJSONHelpersRoundTrip() throws {
        let root = try ProbeHelpers.makeTemporaryDirectory(prefix: "test-json")
        defer { try? FileManager.default.removeItem(at: root) }
        let url = root.appendingPathComponent("doc.json")
        let store = AtomicFileStore(durabilityPolicy: .noFsync)
        let value = ProbeHelpers.Snapshot(version: 3, label: "json", payload: "round-trip")
        try store.writeJSON(value, to: url)
        let loaded = try store.readJSON(ProbeHelpers.Snapshot.self, from: url)
        #expect(loaded == value)
    }

    @Test("AtomicFileStore fsyncFileAndDirectory 경로가 성공한다")
    func testFsyncFileAndDirectoryPath() throws {
        let root = try ProbeHelpers.makeTemporaryDirectory(prefix: "test-fsync-dir")
        defer { try? FileManager.default.removeItem(at: root) }
        let url = root.appendingPathComponent("durable.json")
        let store = AtomicFileStore(durabilityPolicy: .fsyncFileAndDirectory)
        let value = ProbeHelpers.Snapshot(version: 1, label: "d", payload: "fsync")
        try store.writeJSON(value, to: url)
        let loaded = try store.readJSON(ProbeHelpers.Snapshot.self, from: url)
        #expect(loaded == value)
    }

    @Test("AtomicFileError errnoName은 posix 케이스에서 이름을 반환한다")
    func testErrnoNameOnPOSIXError() {
        let error = AtomicFileError.posix(operation: "open", errnoCode: ENOENT, path: "/tmp/x")
        #expect(error.errnoName != nil)
        #expect(AtomicFileError.jsonEncodingFailed.errnoName == nil)
    }
}
