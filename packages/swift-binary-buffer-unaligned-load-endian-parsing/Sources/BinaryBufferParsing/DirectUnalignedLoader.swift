/// Design B: direct `loadUnaligned` + `UInt32/UInt64(bigEndian:)` with manual offsets.
/// Performs only the minimal size check needed to avoid out-of-bounds raw access.
public enum DirectUnalignedLoader {
    public static func parseFrame(
        from buffer: UnsafeRawBufferPointer
    ) throws -> BinaryFrame {
        guard buffer.count >= BinaryFrame.headerByteCount else {
            throw BinaryParseError.truncatedHeader
        }
        let tag = buffer.loadUnaligned(fromByteOffset: 0, as: UInt8.self)
        guard tag == BinaryFrame.supportedTag else {
            throw BinaryParseError.unsupportedTag
        }
        let lengthHost = buffer.loadUnaligned(
            fromByteOffset: FrameFixtures.lengthFieldOffset,
            as: UInt32.self
        )
        let lengthField = UInt32(bigEndian: lengthHost)
        let sequenceHost = buffer.loadUnaligned(
            fromByteOffset: FrameFixtures.sequenceFieldOffset,
            as: UInt64.self
        )
        let sequence = UInt64(bigEndian: sequenceHost)
        let payloadCount = try BinaryFrameReader.payloadCount(from: lengthField)
        let payloadEnd = FrameFixtures.payloadOffset + payloadCount
        guard payloadEnd <= buffer.count else {
            throw BinaryParseError.truncatedPayload
        }
        if payloadEnd < buffer.count {
            throw BinaryParseError.trailingBytes
        }
        let payload = Array(buffer[FrameFixtures.payloadOffset..<payloadEnd])
        return BinaryFrame(tag: tag, sequence: sequence, payload: payload)
    }

    public static func parseFrame(from bytes: [UInt8]) throws -> BinaryFrame {
        try bytes.withUnsafeBytes { raw in
            try parseFrame(from: raw)
        }
    }
}
