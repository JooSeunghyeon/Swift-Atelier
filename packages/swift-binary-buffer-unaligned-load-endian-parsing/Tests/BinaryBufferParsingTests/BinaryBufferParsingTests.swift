import Foundation
import Testing
@testable import BinaryBufferParsing

@Suite("바이너리 버퍼 비정렬 로드·엔디안 파싱 테스트")
struct BinaryBufferParsingTests {

    @Test("자식 프로세스: misaligned load는 비정상 종료한다")
    func testMisalignedLoadExitsInChildProcess() throws {
        let result = try ProbeRunner.run(mode: .load)
        #expect(result.exitCode != 0)
        let combined = result.standardOutput + result.standardError
        #expect(
            combined.contains("misaligned")
                || combined.contains("Fatal error")
                || result.exitCode != 0
        )
    }

    @Test("자식 프로세스: loadUnaligned는 exit 0이다")
    func testLoadUnalignedSucceedsInChildProcess() throws {
        let result = try ProbeRunner.run(mode: .loadUnaligned)
        #expect(result.exitCode == 0)
        #expect(result.standardOutput.contains("LOAD_UNALIGNED_OK"))
        #expect(result.didSucceed)
    }

    @Test("프로브 실행 파일을 패키지 .build에서 찾는다")
    func testProbeExecutableIsLocatable() throws {
        let url = try ProbeRunner.locateExecutable()
        #expect(FileManager.default.isExecutableFile(atPath: url.path))
        #expect(url.lastPathComponent == ProbeRunner.executableName)
    }

    @Test("네트워크 big-endian [0x00,0x00,0x01,0x00] 해석")
    func testNetworkBigEndianVersusHostRaw() {
        let readout = EndianObservation.compareNetworkLength256()
        #expect(readout.expectedNetworkValue == 256)
        #expect(readout.viaBigEndianInitializer == 256)
        #expect(readout.viaBitShiftAssembly == 256)
        #if _endian(little)
        #expect(readout.rawHostEndian == 65_536)
        #else
        #expect(readout.rawHostEndian == 256)
        #endif
    }

    @Test("Data 슬라이스 startIndex는 0이 아니고 raw는 0-based다")
    func testDataSliceStartIndexVersusZeroBasedRaw() {
        let sample = FrameFixtures.sampleValidFrame()
        let snapshot = SliceIndexObservation.observeSliceVersusRaw(frameBytes: sample.bytes)
        #expect(snapshot.sliceStartIndex == 3)
        #expect(snapshot.sliceCount == sample.bytes.count)
        #expect(snapshot.rawCount == snapshot.sliceCount)
        #expect(snapshot.rawByteAtZero == BinaryFrame.supportedTag)
        #expect(snapshot.frameTag == BinaryFrame.supportedTag)
    }

    @Test("slice.startIndex를 fromByteOffset로 넘기면 잘못된 길이를 읽는다")
    func testSliceStartIndexBugReadsWrongValue() {
        let sample = FrameFixtures.sampleValidFrame()
        let bug = SliceIndexObservation.attemptLoadUsingSliceStartIndex(frameBytes: sample.bytes)
        #expect(bug.usedOffset == 3)
        #expect(!bug.isOutOfBounds)
        #expect(bug.didReadWrongValue)
        #expect(bug.correctLength == UInt32(sample.frame.payload.count))
        #expect(bug.valueIfInBounds != bug.correctLength)
    }

    @Test("짧은 슬라이스에서 startIndex offset은 OOB다")
    func testSliceStartIndexBugOutOfBoundsOnShortSlice() {
        let bug = SliceIndexObservation.attemptOutOfBoundsUsingSliceStartIndex()
        #expect(bug.usedOffset == 3)
        #expect(bug.isOutOfBounds)
        #expect(bug.valueIfInBounds == nil)
        #expect(bug.rawCount < bug.usedOffset + MemoryLayout<UInt32>.size)
    }

    @Test("withUnsafeBytes 0-based offset에서 길이를 올바르게 읽는다")
    func testZeroBasedRawLengthRead() {
        let sample = FrameFixtures.sampleValidFrame()
        let length = SliceIndexObservation.loadLengthFromZeroBasedRaw(frameBytes: sample.bytes)
        #expect(length == UInt32(sample.frame.payload.count))
    }

    @Test("BinaryFrameReader 유효 프레임 라운드트립")
    func testBinaryFrameReaderValidRoundtrip() throws {
        let sample = FrameFixtures.sampleValidFrame()
        let parsed = try BinaryFrameReader.parseFrame(from: sample.bytes)
        #expect(parsed == sample.frame)
    }

    @Test("DirectUnalignedLoader 유효 프레임 라운드트립")
    func testDirectUnalignedLoaderRoundtrip() throws {
        let sample = FrameFixtures.sampleValidFrame()
        let parsed = try DirectUnalignedLoader.parseFrame(from: sample.bytes)
        #expect(parsed == sample.frame)
    }

    @Test("빈 버퍼는 truncatedHeader")
    func testEmptyBufferTruncatedHeader() {
        #expect(throws: BinaryParseError.truncatedHeader) {
            try BinaryFrameReader.parseFrame(from: [UInt8]())
        }
    }

    @Test("헤더 잘림은 truncatedHeader")
    func testTruncatedHeader() {
        let sample = FrameFixtures.sampleValidFrame()
        let truncated = Array(sample.bytes.prefix(BinaryFrame.headerByteCount - 1))
        #expect(throws: BinaryParseError.truncatedHeader) {
            try BinaryFrameReader.parseFrame(from: truncated)
        }
    }

    @Test("페이로드 잘림은 truncatedPayload")
    func testTruncatedPayload() {
        var bytes = FrameFixtures.encodeFrame(
            tag: BinaryFrame.supportedTag,
            sequence: 7,
            payload: [1, 2, 3, 4, 5]
        )
        bytes.removeLast(3)
        #expect(throws: BinaryParseError.truncatedPayload) {
            try BinaryFrameReader.parseFrame(from: bytes)
        }
    }

    @Test("잔여 바이트는 trailingBytes")
    func testTrailingBytes() {
        var bytes = FrameFixtures.sampleValidFrame().bytes
        bytes.append(0xEE)
        #expect(throws: BinaryParseError.trailingBytes) {
            try BinaryFrameReader.parseFrame(from: bytes)
        }
    }

    @Test("지원하지 않는 tag는 unsupportedTag")
    func testUnsupportedTag() {
        let bytes = FrameFixtures.encodeFrame(tag: 0xAB, sequence: 1, payload: [])
        #expect(throws: BinaryParseError.unsupportedTag) {
            try BinaryFrameReader.parseFrame(from: bytes)
        }
    }

    @Test("정수 덧셈 오버플로는 payloadLengthOverflow")
    func testIntegerOverflowCheckedAdd() {
        #expect(throws: BinaryParseError.payloadLengthOverflow) {
            try BinaryFrameReader.checkedAdd(Int.max - 1, 5)
        }
        #expect(throws: BinaryParseError.payloadLengthOverflow) {
            _ = try BinaryFrameReader.checkedAdd(Int.max, 1)
        }
    }

    @Test("음수 길이 require는 payloadLengthOverflow")
    func testNegativeRequireIsOverflow() {
        let bytes: [UInt8] = [0x01, 0x02, 0x03, 0x04]
        bytes.withUnsafeBytes { raw in
            var cursor = BinaryCursor(raw)
            #expect(throws: BinaryParseError.payloadLengthOverflow) {
                try cursor.require(-1)
            }
        }
    }

    @Test("UInt32 최대 페이로드 길이는 이 플랫폼에서 Int로 표현 가능하다")
    func testMaxUInt32PayloadCountFitsOnThisPlatform() throws {
        let count = try BinaryFrameReader.payloadCount(from: UInt32.max)
        #expect(count == Int(UInt32.max))
        let total = try BinaryFrameReader.totalFrameByteCount(payloadLength: UInt32.max)
        #expect(total == BinaryFrame.headerByteCount + Int(UInt32.max))
    }

    @Test("loadUnaligned 전략과 bit-shift 조립 패리티")
    func testLoadUnalignedAndBitShiftParity() throws {
        let payloads: [[UInt8]] = [
            [],
            [0x00],
            [0xFF, 0x00, 0x11, 0x22],
            Array(repeating: 0x5A, count: 64)
        ]
        for (index, payload) in payloads.enumerated() {
            let bytes = FrameFixtures.encodeFrame(
                tag: BinaryFrame.supportedTag,
                sequence: UInt64(index) + 1_000,
                payload: payload
            )
            let viaUnaligned = try BinaryFrameReader.parseFrame(
                from: bytes,
                strategy: .loadUnaligned
            )
            let viaShift = try BitShiftAssembler.parseFrame(from: bytes)
            #expect(viaUnaligned == viaShift)
            #expect(viaUnaligned.payload == payload)
        }
    }

    @Test("Data 슬라이스 withUnsafeBytes로도 BinaryFrameReader가 동작한다")
    func testParseFromDataSlice() throws {
        let sample = FrameFixtures.sampleValidFrame()
        let packet = Data([0xAA, 0xBB, 0xCC] + sample.bytes)
        let slice = packet.dropFirst(3)
        #expect(slice.startIndex == 3)
        let parsed = try BinaryFrameReader.parseFrame(from: slice)
        #expect(parsed == sample.frame)
    }

    @Test("빈 페이로드 프레임")
    func testEmptyPayloadFrame() throws {
        let bytes = FrameFixtures.encodeFrame(
            tag: BinaryFrame.supportedTag,
            sequence: 0,
            payload: []
        )
        let parsed = try BinaryFrameReader.parseFrame(from: bytes)
        #expect(parsed.payload.isEmpty)
        #expect(parsed.sequence == 0)
        #expect(bytes.count == BinaryFrame.headerByteCount)
    }

    @Test("헤더만 있는 잘린 시퀀스 필드는 truncatedHeader")
    func testPartialSequenceIsTruncatedHeader() {
        var bytes = FrameFixtures.encodeFrame(
            tag: BinaryFrame.supportedTag,
            sequence: 99,
            payload: []
        )
        bytes.removeLast(4)
        #expect(throws: BinaryParseError.truncatedHeader) {
            try BinaryFrameReader.parseFrame(from: bytes)
        }
    }

    @Test("allowTrailingBytes면 잔여를 허용한다")
    func testAllowTrailingBytes() throws {
        var bytes = FrameFixtures.sampleValidFrame().bytes
        bytes.append(contentsOf: [0x01, 0x02])
        let parsed = try BinaryFrameReader.parseFrame(
            from: bytes,
            allowTrailingBytes: true
        )
        #expect(parsed == FrameFixtures.sampleValidFrame().frame)
    }

    @Test("DirectUnalignedLoader도 trailingBytes를 거부한다")
    func testDirectLoaderRejectsTrailing() {
        var bytes = FrameFixtures.sampleValidFrame().bytes
        bytes.append(0x00)
        #expect(throws: BinaryParseError.trailingBytes) {
            try DirectUnalignedLoader.parseFrame(from: bytes)
        }
    }

    @Test("encode 길이 필드는 네트워크 big-endian이다")
    func testEncodedLengthIsNetworkOrder() {
        let bytes = FrameFixtures.encodeFrame(
            tag: BinaryFrame.supportedTag,
            sequence: 1,
            payload: Array(repeating: 0, count: 256)
        )
        let lengthBytes = Array(bytes[1..<5])
        #expect(lengthBytes == FrameFixtures.networkOrderLength256Bytes())
    }
}
