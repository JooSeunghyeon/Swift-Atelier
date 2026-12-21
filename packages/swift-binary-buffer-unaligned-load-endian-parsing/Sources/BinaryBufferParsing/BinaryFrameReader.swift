import Foundation

/// Design C: bounds-checked reader using `loadUnaligned` + big-endian conversion.
public enum BinaryFrameReader {
    public enum IntegerStrategy: Sendable {
        case loadUnaligned
        case bitShift
    }

    public static func parseFrame(
        from buffer: UnsafeRawBufferPointer,
        strategy: IntegerStrategy = .loadUnaligned,
        allowTrailingBytes: Bool = false
    ) throws -> BinaryFrame {
        var cursor = BinaryCursor(buffer)
        return try parseFrame(
            cursor: &cursor,
            strategy: strategy,
            allowTrailingBytes: allowTrailingBytes
        )
    }

    public static func parseFrame(
        from data: Data,
        strategy: IntegerStrategy = .loadUnaligned,
        allowTrailingBytes: Bool = false
    ) throws -> BinaryFrame {
        try data.withUnsafeBytes { raw in
            try parseFrame(
                from: raw,
                strategy: strategy,
                allowTrailingBytes: allowTrailingBytes
            )
        }
    }

    public static func parseFrame(
        from bytes: [UInt8],
        strategy: IntegerStrategy = .loadUnaligned,
        allowTrailingBytes: Bool = false
    ) throws -> BinaryFrame {
        try bytes.withUnsafeBytes { raw in
            try parseFrame(
                from: raw,
                strategy: strategy,
                allowTrailingBytes: allowTrailingBytes
            )
        }
    }

    private static func parseFrame(
        cursor: inout BinaryCursor,
        strategy: IntegerStrategy,
        allowTrailingBytes: Bool
    ) throws -> BinaryFrame {
        guard cursor.remaining > 0 else {
            throw BinaryParseError.truncatedHeader
        }
        let tag = try cursor.readUInt8()
        guard tag == BinaryFrame.supportedTag else {
            throw BinaryParseError.unsupportedTag
        }
        let lengthField: UInt32
        let sequence: UInt64
        switch strategy {
        case .loadUnaligned:
            lengthField = try cursor.readUInt32BigEndianUnaligned()
            sequence = try cursor.readUInt64BigEndianUnaligned()
        case .bitShift:
            lengthField = try cursor.readUInt32BigEndianBitShift()
            sequence = try cursor.readUInt64BigEndianBitShift()
        }
        let payloadCount = try payloadCount(from: lengthField)
        guard payloadCount <= cursor.remaining else {
            throw BinaryParseError.truncatedPayload
        }
        let payload = try cursor.readExactBytes(payloadCount)
        if !allowTrailingBytes {
            try cursor.expectExhausted()
        }
        return BinaryFrame(tag: tag, sequence: sequence, payload: payload)
    }

    /// Rejects lengths that cannot fit in `Int` or would overflow when added to the header.
    public static func payloadCount(from lengthField: UInt32) throws -> Int {
        let total = try totalFrameByteCount(payloadLength: lengthField)
        return total - BinaryFrame.headerByteCount
    }

    /// `headerByteCount + payloadLength` with overflow checking via widening addition.
    public static func totalFrameByteCount(payloadLength: UInt32) throws -> Int {
        let total = UInt64(BinaryFrame.headerByteCount) + UInt64(payloadLength)
        guard total <= UInt64(Int.max) else {
            throw BinaryParseError.payloadLengthOverflow
        }
        return Int(total)
    }

    /// Integer addition that throws `payloadLengthOverflow` instead of wrapping.
    public static func checkedAdd(_ lhs: Int, _ rhs: Int) throws -> Int {
        if rhs > 0, lhs > Int.max - rhs {
            throw BinaryParseError.payloadLengthOverflow
        }
        if rhs < 0, lhs < Int.min - rhs {
            throw BinaryParseError.payloadLengthOverflow
        }
        return lhs + rhs
    }
}
