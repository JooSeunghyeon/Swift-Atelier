import Foundation

/// Contrasts `Data` slice non-zero `startIndex` with 0-based `withUnsafeBytes`.
public enum SliceIndexObservation {
    public struct Snapshot: Equatable, Sendable {
        public let packetCount: Int
        public let sliceStartIndex: Int
        public let sliceCount: Int
        public let rawCount: Int
        public let rawByteAtZero: UInt8
        public let frameTag: UInt8

        public init(
            packetCount: Int,
            sliceStartIndex: Int,
            sliceCount: Int,
            rawCount: Int,
            rawByteAtZero: UInt8,
            frameTag: UInt8
        ) {
            self.packetCount = packetCount
            self.sliceStartIndex = sliceStartIndex
            self.sliceCount = sliceCount
            self.rawCount = rawCount
            self.rawByteAtZero = rawByteAtZero
            self.frameTag = frameTag
        }
    }

    public struct MisindexedRead: Equatable, Sendable {
        public let usedOffset: Int
        public let rawCount: Int
        public let isOutOfBounds: Bool
        public let valueIfInBounds: UInt32?
        public let correctLength: UInt32

        public init(
            usedOffset: Int,
            rawCount: Int,
            isOutOfBounds: Bool,
            valueIfInBounds: UInt32?,
            correctLength: UInt32
        ) {
            self.usedOffset = usedOffset
            self.rawCount = rawCount
            self.isOutOfBounds = isOutOfBounds
            self.valueIfInBounds = valueIfInBounds
            self.correctLength = correctLength
        }

        public var didReadWrongValue: Bool {
            guard let valueIfInBounds else {
                return false
            }
            return valueIfInBounds != correctLength
        }
    }

    public static func observeSliceVersusRaw(
        prefix: [UInt8] = [0xAA, 0xBB, 0xCC],
        frameBytes: [UInt8]
    ) -> Snapshot {
        let packet = Data(prefix + frameBytes)
        let slice = packet.dropFirst(prefix.count)
        return slice.withUnsafeBytes { raw in
            let first: UInt8 = raw.count > 0 ? raw[0] : 0
            return Snapshot(
                packetCount: packet.count,
                sliceStartIndex: slice.startIndex,
                sliceCount: slice.count,
                rawCount: raw.count,
                rawByteAtZero: first,
                frameTag: frameBytes.isEmpty ? 0 : frameBytes[0]
            )
        }
    }

    /// Classic bug: pass `Data` slice `startIndex` into `loadUnaligned(fromByteOffset:)`.
    /// Inside `withUnsafeBytes` the pointer is 0-based, so that offset is wrong or OOB.
    public static func attemptLoadUsingSliceStartIndex(
        prefix: [UInt8] = [0xAA, 0xBB, 0xCC],
        frameBytes: [UInt8]
    ) -> MisindexedRead {
        let packet = Data(prefix + frameBytes)
        let slice = packet.dropFirst(prefix.count)
        let wrongOffset = slice.startIndex
        let correctLength = loadLengthFromZeroBasedRaw(prefix: prefix, frameBytes: frameBytes)
        return slice.withUnsafeBytes { raw in
            let needed = wrongOffset + MemoryLayout<UInt32>.size
            if needed > raw.count {
                return MisindexedRead(
                    usedOffset: wrongOffset,
                    rawCount: raw.count,
                    isOutOfBounds: true,
                    valueIfInBounds: nil,
                    correctLength: correctLength
                )
            }
            let value = raw.loadUnaligned(fromByteOffset: wrongOffset, as: UInt32.self)
            return MisindexedRead(
                usedOffset: wrongOffset,
                rawCount: raw.count,
                isOutOfBounds: false,
                valueIfInBounds: value,
                correctLength: correctLength
            )
        }
    }

    /// Short slice where `startIndex + sizeof(UInt32)` exceeds `withUnsafeBytes` count.
    public static func attemptOutOfBoundsUsingSliceStartIndex() -> MisindexedRead {
        let frameBytes: [UInt8] = [0x01, 0x00, 0x00, 0x00, 0x00]
        return attemptLoadUsingSliceStartIndex(frameBytes: frameBytes)
    }

    /// Correct path: read length at offset 1 from 0-based raw bytes of the slice.
    public static func loadLengthFromZeroBasedRaw(
        prefix: [UInt8] = [0xAA, 0xBB, 0xCC],
        frameBytes: [UInt8]
    ) -> UInt32 {
        let packet = Data(prefix + frameBytes)
        let slice = packet.dropFirst(prefix.count)
        return slice.withUnsafeBytes { raw in
            let hostRaw = raw.loadUnaligned(
                fromByteOffset: FrameFixtures.lengthFieldOffset,
                as: UInt32.self
            )
            return UInt32(bigEndian: hostRaw)
        }
    }
}
