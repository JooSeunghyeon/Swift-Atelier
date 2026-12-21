/// Design D: explicit big-endian byte assembly inside the bounds-checked reader.
public enum BitShiftAssembler {
    public static func parseFrame(
        from buffer: UnsafeRawBufferPointer,
        allowTrailingBytes: Bool = false
    ) throws -> BinaryFrame {
        try BinaryFrameReader.parseFrame(
            from: buffer,
            strategy: .bitShift,
            allowTrailingBytes: allowTrailingBytes
        )
    }

    public static func parseFrame(
        from bytes: [UInt8],
        allowTrailingBytes: Bool = false
    ) throws -> BinaryFrame {
        try bytes.withUnsafeBytes { raw in
            try parseFrame(from: raw, allowTrailingBytes: allowTrailingBytes)
        }
    }
}
