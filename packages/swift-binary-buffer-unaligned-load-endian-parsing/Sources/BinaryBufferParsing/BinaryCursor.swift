/// Bounds-checked cursor over an `UnsafeRawBufferPointer`.
/// Tracks a byte offset and rejects reads that would overflow or overrun.
public struct BinaryCursor {
    private let buffer: UnsafeRawBufferPointer
    public private(set) var offset: Int

    public init(_ buffer: UnsafeRawBufferPointer) {
        self.buffer = buffer
        self.offset = 0
    }

    public var remaining: Int {
        buffer.count - offset
    }

    public var hasRemainingBytes: Bool {
        remaining > 0
    }

    public mutating func require(_ byteCount: Int) throws {
        guard byteCount >= 0 else {
            throw BinaryParseError.payloadLengthOverflow
        }
        guard offset >= 0, offset <= buffer.count else {
            throw BinaryParseError.truncatedHeader
        }
        _ = try BinaryFrameReader.checkedAdd(offset, byteCount)
        let available = buffer.count - offset
        guard byteCount <= available else {
            if offset < BinaryFrame.headerByteCount {
                throw BinaryParseError.truncatedHeader
            }
            throw BinaryParseError.truncatedPayload
        }
    }

    public mutating func readUInt8() throws -> UInt8 {
        try require(1)
        let value = buffer[offset]
        offset += 1
        return value
    }

    /// Design B/C path: `loadUnaligned` + `UInt32(bigEndian:)`.
    public mutating func readUInt32BigEndianUnaligned() throws -> UInt32 {
        try require(MemoryLayout<UInt32>.size)
        let hostRaw = buffer.loadUnaligned(fromByteOffset: offset, as: UInt32.self)
        offset += MemoryLayout<UInt32>.size
        return UInt32(bigEndian: hostRaw)
    }

    /// Design B/C path: `loadUnaligned` + `UInt64(bigEndian:)`.
    public mutating func readUInt64BigEndianUnaligned() throws -> UInt64 {
        try require(MemoryLayout<UInt64>.size)
        let hostRaw = buffer.loadUnaligned(fromByteOffset: offset, as: UInt64.self)
        offset += MemoryLayout<UInt64>.size
        return UInt64(bigEndian: hostRaw)
    }

    /// Design D path: explicit big-endian byte shifts.
    public mutating func readUInt32BigEndianBitShift() throws -> UInt32 {
        try require(MemoryLayout<UInt32>.size)
        let value = EndianObservation.assembleUInt32BigEndian(from: buffer, at: offset)
        offset += MemoryLayout<UInt32>.size
        return value
    }

    /// Design D path: explicit big-endian byte shifts.
    public mutating func readUInt64BigEndianBitShift() throws -> UInt64 {
        try require(MemoryLayout<UInt64>.size)
        let value = EndianObservation.assembleUInt64BigEndian(from: buffer, at: offset)
        offset += MemoryLayout<UInt64>.size
        return value
    }

    public mutating func readExactBytes(_ count: Int) throws -> [UInt8] {
        try require(count)
        let start = offset
        let end = offset + count
        offset = end
        return Array(buffer[start..<end])
    }

    public mutating func expectExhausted() throws {
        guard remaining == 0 else {
            throw BinaryParseError.trailingBytes
        }
    }
}
