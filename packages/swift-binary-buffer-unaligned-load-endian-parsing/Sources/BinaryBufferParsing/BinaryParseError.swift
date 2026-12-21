/// Typed errors returned by bounds-checked binary frame parsing.
public enum BinaryParseError: Error, Equatable, Sendable {
    case truncatedHeader
    case truncatedPayload
    case trailingBytes
    case unsupportedTag
    case payloadLengthOverflow
}
