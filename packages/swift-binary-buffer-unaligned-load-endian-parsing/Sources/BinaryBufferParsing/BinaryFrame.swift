/// Parsed binary frame: 1-byte tag + 4-byte BE length + 8-byte BE sequence + payload.
public struct BinaryFrame: Equatable, Sendable {
    public static let headerByteCount: Int = 13
    public static let supportedTag: UInt8 = 0x01

    public let tag: UInt8
    public let sequence: UInt64
    public let payload: [UInt8]

    public init(tag: UInt8, sequence: UInt64, payload: [UInt8]) {
        self.tag = tag
        self.sequence = sequence
        self.payload = payload
    }

    public var lengthField: UInt32 {
        UInt32(payload.count)
    }
}
