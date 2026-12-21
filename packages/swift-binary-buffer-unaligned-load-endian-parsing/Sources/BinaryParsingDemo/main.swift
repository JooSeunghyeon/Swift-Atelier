import Foundation
import BinaryBufferParsing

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
struct BinaryParsingDemo {
    static func main() {
        print("=== Swift UnsafeRawBufferPointer / Data 슬라이스 바이너리 파싱 설계 비교 ===\n")
        var checker = CheckRunner()

        print("## 1. 비정렬 load 트랩 vs loadUnaligned (자식 프로세스 프로브)")
        do {
            let trap = try ProbeRunner.run(mode: .load)
            checker.verify(
                trap.exitCode != 0,
                "load(fromByteOffset: 1) 자식 프로세스 비정상 종료 (exit \(trap.exitCode))"
            )
            let ok = try ProbeRunner.run(mode: .loadUnaligned)
            checker.verify(
                ok.exitCode == 0 && ok.standardOutput.contains("LOAD_UNALIGNED_OK"),
                "loadUnaligned(fromByteOffset: 1) 자식 프로세스 exit 0"
            )
            print("  load stderr 일부: \(firstLine(trap.standardError))")
            print("  loadUnaligned stdout: \(ok.standardOutput.trimmingCharacters(in: .whitespacesAndNewlines))")
        } catch {
            checker.verify(false, "프로브 실행 실패: \(error)")
        }

        print("\n## 2. 호스트 엔디안 raw loadUnaligned vs 네트워크 big-endian")
        let endian = EndianObservation.compareNetworkLength256()
        checker.verify(
            endian.expectedNetworkValue == 256,
            "기대 네트워크 값 256"
        )
        checker.verify(
            endian.viaBigEndianInitializer == 256 && endian.viaBitShiftAssembly == 256,
            "UInt32(bigEndian:)와 bit-shift 조립 모두 256"
        )
        #if _endian(little)
        checker.verify(
            endian.rawHostEndian == 65_536,
            "little-endian 호스트 raw loadUnaligned == 65536 (0x00010000)"
        )
        #else
        checker.verify(
            endian.rawHostEndian == 256,
            "big-endian 호스트 raw loadUnaligned == 256"
        )
        #endif
        print("  rawHost=\(endian.rawHostEndian) bigEndianInit=\(endian.viaBigEndianInitializer) bitShift=\(endian.viaBitShiftAssembly)")

        print("\n## 3. Data 슬라이스 startIndex vs withUnsafeBytes 0-based")
        let sample = FrameFixtures.sampleValidFrame()
        let snapshot = SliceIndexObservation.observeSliceVersusRaw(frameBytes: sample.bytes)
        checker.verify(snapshot.sliceStartIndex == 3, "slice.startIndex == 3")
        checker.verify(
            snapshot.rawCount == snapshot.sliceCount && snapshot.rawByteAtZero == snapshot.frameTag,
            "raw는 0-based이고 raw[0] == 프레임 tag"
        )
        let bug = SliceIndexObservation.attemptLoadUsingSliceStartIndex(frameBytes: sample.bytes)
        checker.verify(
            bug.usedOffset == 3 && bug.didReadWrongValue,
            "slice.startIndex를 fromByteOffset로 넘기면 잘못된 값 (offset 3 → \(String(describing: bug.valueIfInBounds)), 올바른 길이 \(bug.correctLength))"
        )
        let oob = SliceIndexObservation.attemptOutOfBoundsUsingSliceStartIndex()
        checker.verify(
            oob.isOutOfBounds && oob.usedOffset == 3,
            "짧은 슬라이스에서 startIndex offset은 OOB (raw.count=\(oob.rawCount))"
        )
        let fixedLength = SliceIndexObservation.loadLengthFromZeroBasedRaw(frameBytes: sample.bytes)
        checker.verify(
            fixedLength == UInt32(sample.frame.payload.count),
            "offset 0 기반 raw에서 길이 필드 = \(sample.frame.payload.count)"
        )

        print("\n## 4. Design B Direct loadUnaligned 라운드트립")
        do {
            let parsed = try DirectUnalignedLoader.parseFrame(from: sample.bytes)
            checker.verify(parsed == sample.frame, "DirectUnalignedLoader 라운드트립")
        } catch {
            checker.verify(false, "DirectUnalignedLoader 실패: \(error)")
        }

        print("\n## 5. Design C BinaryFrameReader 경계 오류")
        do {
            let parsed = try BinaryFrameReader.parseFrame(from: sample.bytes)
            checker.verify(parsed == sample.frame, "BinaryFrameReader 유효 프레임")
        } catch {
            checker.verify(false, "BinaryFrameReader 유효 프레임 실패: \(error)")
        }
        checker.verify(
            (try? BinaryFrameReader.parseFrame(from: [UInt8]())) == nil,
            "빈 버퍼 → truncatedHeader"
        )
        let truncatedHeader = Array(sample.bytes.prefix(8))
        checker.verify(
            failsWith(.truncatedHeader) {
                try BinaryFrameReader.parseFrame(from: truncatedHeader)
            },
            "헤더 잘림 → truncatedHeader"
        )
        var truncatedPayload = FrameFixtures.encodeFrame(
            tag: BinaryFrame.supportedTag,
            sequence: 1,
            payload: [1, 2, 3, 4]
        )
        truncatedPayload.removeLast(2)
        checker.verify(
            failsWith(.truncatedPayload) {
                try BinaryFrameReader.parseFrame(from: truncatedPayload)
            },
            "페이로드 잘림 → truncatedPayload"
        )
        var trailing = sample.bytes
        trailing.append(0xFF)
        checker.verify(
            failsWith(.trailingBytes) {
                try BinaryFrameReader.parseFrame(from: trailing)
            },
            "잔여 바이트 → trailingBytes"
        )
        let badTag = FrameFixtures.encodeFrame(tag: 0x7F, sequence: 1, payload: [])
        checker.verify(
            failsWith(.unsupportedTag) {
                try BinaryFrameReader.parseFrame(from: badTag)
            },
            "잘못된 tag → unsupportedTag"
        )

        print("\n## 6. Design D bit-shift와 loadUnaligned 패리티")
        do {
            let viaUnaligned = try BinaryFrameReader.parseFrame(
                from: sample.bytes,
                strategy: .loadUnaligned
            )
            let viaShift = try BitShiftAssembler.parseFrame(from: sample.bytes)
            checker.verify(viaUnaligned == viaShift, "loadUnaligned와 bit-shift 결과 동일")
        } catch {
            checker.verify(false, "패리티 비교 실패: \(error)")
        }

        print("\n## 7. Design A 요약")
        print("  NaiveAlignedLoader.load(fromByteOffset:as:)는 비정렬 오프셋에서 런타임 트랩")
        print("  (섹션 1 자식 프로세스에서 관측). 엔디안 변환·경계 검사 없음.")

        if checker.allPassed {
            print("\nALL_CHECKS_PASSED")
        } else {
            print("\nSOME_CHECKS_FAILED")
            exit(1)
        }
    }

    static func failsWith(
        _ expected: BinaryParseError,
        body: () throws -> BinaryFrame
    ) -> Bool {
        do {
            _ = try body()
            return false
        } catch let error as BinaryParseError {
            return error == expected
        } catch {
            return false
        }
    }

    static func firstLine(_ text: String) -> String {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            return "(empty)"
        }
        return String(trimmed.split(separator: "\n", omittingEmptySubsequences: false).first ?? Substring(trimmed))
    }
}
