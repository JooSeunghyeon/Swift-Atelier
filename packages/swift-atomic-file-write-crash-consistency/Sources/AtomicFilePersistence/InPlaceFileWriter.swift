import Foundation

#if canImport(Glibc)
import Glibc
#elseif canImport(Darwin)
import Darwin
#endif

/// Naive writer: opens the destination with `O_WRONLY | O_CREAT | O_TRUNC`
/// and writes in chunks. A mid-write failure leaves a truncated or empty file.
public struct InPlaceFileWriter: Sendable {
    public var failAfterBytes: Int?

    public init(failAfterBytes: Int? = nil) {
        self.failAfterBytes = failAfterBytes
    }

    public func write(data: Data, to url: URL) throws {
        let path = url.path
        let flags = O_WRONLY | O_CREAT | O_TRUNC
        let fd = try POSIXSupport.openFileDescriptor(
            path: path,
            flags: flags,
            mode: POSIXSupport.defaultFileMode
        )
        defer {
            POSIXSupport.closeFileDescriptor(fd)
        }
        try POSIXSupport.writeAll(
            fd: fd,
            data: data,
            path: path,
            failAfterBytes: failAfterBytes
        )
    }
}
