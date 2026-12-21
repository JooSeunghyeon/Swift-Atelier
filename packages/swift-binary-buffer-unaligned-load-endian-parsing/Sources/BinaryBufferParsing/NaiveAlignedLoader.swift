/// Design A (Naive): `load(fromByteOffset:as:)` without endian conversion or bounds checks.
/// Misaligned multi-byte loads at offset 1 trap at runtime on this toolchain.
public enum NaiveAlignedLoader {
    /// Intentionally unsafe. Call only from an isolated subprocess probe.
    public static func loadLengthFieldHostEndian(
        from buffer: UnsafeRawBufferPointer
    ) -> UInt32 {
        buffer.load(
            fromByteOffset: FrameFixtures.lengthFieldOffset,
            as: UInt32.self
        )
    }

    /// Intentionally unsafe full-frame parse using aligned `load` and host endianness.
    public static func parseFrameHostEndian(
        from buffer: UnsafeRawBufferPointer
    ) -> BinaryFrame {
        let tag = buffer.load(fromByteOffset: 0, as: UInt8.self)
        let length = buffer.load(
            fromByteOffset: FrameFixtures.lengthFieldOffset,
            as: UInt32.self
        )
        let sequence = buffer.load(
            fromByteOffset: FrameFixtures.sequenceFieldOffset,
            as: UInt64.self
        )
        let payloadStart = FrameFixtures.payloadOffset
        let payloadEnd = payloadStart + Int(length)
        let payload = Array(buffer[payloadStart..<payloadEnd])
        return BinaryFrame(tag: tag, sequence: sequence, payload: payload)
    }
}
