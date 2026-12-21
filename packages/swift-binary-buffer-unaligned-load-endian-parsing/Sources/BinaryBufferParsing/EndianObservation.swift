/// Shows host-endian raw `loadUnaligned` vs network big-endian interpretation.
public enum EndianObservation {
    public struct LengthReadout: Equatable, Sendable {
        public let rawHostEndian: UInt32
        public let viaBigEndianInitializer: UInt32
        public let viaBitShiftAssembly: UInt32
        public let expectedNetworkValue: UInt32

        public init(
            rawHostEndian: UInt32,
            viaBigEndianInitializer: UInt32,
            viaBitShiftAssembly: UInt32,
            expectedNetworkValue: UInt32
        ) {
            self.rawHostEndian = rawHostEndian
            self.viaBigEndianInitializer = viaBigEndianInitializer
            self.viaBitShiftAssembly = viaBitShiftAssembly
            self.expectedNetworkValue = expectedNetworkValue
        }
    }

    /// Reads `[0x00, 0x00, 0x01, 0x00]` three ways. On little-endian hosts the raw
    /// host-endian load yields `65536` while both BE conversions yield `256`.
    public static func compareNetworkLength256() -> LengthReadout {
        let bytes = FrameFixtures.networkOrderLength256Bytes()
        return bytes.withUnsafeBytes { raw in
            let hostRaw = raw.loadUnaligned(fromByteOffset: 0, as: UInt32.self)
            let viaBigEndian = UInt32(bigEndian: hostRaw)
            let viaShift = assembleUInt32BigEndian(from: raw, at: 0)
            return LengthReadout(
                rawHostEndian: hostRaw,
                viaBigEndianInitializer: viaBigEndian,
                viaBitShiftAssembly: viaShift,
                expectedNetworkValue: 256
            )
        }
    }

    public static func assembleUInt32BigEndian(
        from buffer: UnsafeRawBufferPointer,
        at offset: Int
    ) -> UInt32 {
        let b0 = UInt32(buffer[offset])
        let b1 = UInt32(buffer[offset + 1])
        let b2 = UInt32(buffer[offset + 2])
        let b3 = UInt32(buffer[offset + 3])
        return (b0 << 24) | (b1 << 16) | (b2 << 8) | b3
    }

    public static func assembleUInt64BigEndian(
        from buffer: UnsafeRawBufferPointer,
        at offset: Int
    ) -> UInt64 {
        let b0 = UInt64(buffer[offset])
        let b1 = UInt64(buffer[offset + 1])
        let b2 = UInt64(buffer[offset + 2])
        let b3 = UInt64(buffer[offset + 3])
        let b4 = UInt64(buffer[offset + 4])
        let b5 = UInt64(buffer[offset + 5])
        let b6 = UInt64(buffer[offset + 6])
        let b7 = UInt64(buffer[offset + 7])
        return (b0 << 56) | (b1 << 48) | (b2 << 40) | (b3 << 32)
            | (b4 << 24) | (b5 << 16) | (b6 << 8) | b7
    }
}
