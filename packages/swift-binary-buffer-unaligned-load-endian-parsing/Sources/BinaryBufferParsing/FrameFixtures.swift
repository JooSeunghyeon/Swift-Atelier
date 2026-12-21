/// Shared frame layout helpers for encode/decode comparisons.
public enum FrameFixtures {
    public static let lengthFieldOffset: Int = 1
    public static let sequenceFieldOffset: Int = 5
    public static let payloadOffset: Int = BinaryFrame.headerByteCount

    /// Builds a network-order (big-endian) frame byte array.
    public static func encodeFrame(
        tag: UInt8,
        sequence: UInt64,
        payload: [UInt8]
    ) -> [UInt8] {
        precondition(payload.count <= Int(UInt32.max))
        var bytes: [UInt8] = []
        bytes.reserveCapacity(BinaryFrame.headerByteCount + payload.count)
        bytes.append(tag)
        appendBigEndianUInt32(UInt32(payload.count), into: &bytes)
        appendBigEndianUInt64(sequence, into: &bytes)
        bytes.append(contentsOf: payload)
        return bytes
    }

    /// Classic network-order length sample: `[0x00, 0x00, 0x01, 0x00]` == 256.
    public static func networkOrderLength256Bytes() -> [UInt8] {
        [0x00, 0x00, 0x01, 0x00]
    }

    public static func sampleValidFrame() -> (bytes: [UInt8], frame: BinaryFrame) {
        let payload: [UInt8] = [0xDE, 0xAD, 0xBE, 0xEF]
        let frame = BinaryFrame(tag: BinaryFrame.supportedTag, sequence: 42, payload: payload)
        let bytes = encodeFrame(tag: frame.tag, sequence: frame.sequence, payload: frame.payload)
        return (bytes, frame)
    }

    public static func appendBigEndianUInt32(_ value: UInt32, into bytes: inout [UInt8]) {
        bytes.append(UInt8((value >> 24) & 0xFF))
        bytes.append(UInt8((value >> 16) & 0xFF))
        bytes.append(UInt8((value >> 8) & 0xFF))
        bytes.append(UInt8(value & 0xFF))
    }

    public static func appendBigEndianUInt64(_ value: UInt64, into bytes: inout [UInt8]) {
        bytes.append(UInt8((value >> 56) & 0xFF))
        bytes.append(UInt8((value >> 48) & 0xFF))
        bytes.append(UInt8((value >> 40) & 0xFF))
        bytes.append(UInt8((value >> 32) & 0xFF))
        bytes.append(UInt8((value >> 24) & 0xFF))
        bytes.append(UInt8((value >> 16) & 0xFF))
        bytes.append(UInt8((value >> 8) & 0xFF))
        bytes.append(UInt8(value & 0xFF))
    }
}
