import Foundation

#if canImport(Glibc)
import Glibc
#elseif canImport(Darwin)
import Darwin
#endif

/// Naive writer: always uses a fixed `<target>.tmp` path without `O_EXCL`
/// and without cleaning up on failure. Leaves orphan `.tmp` files and races
/// when two writers share the same fixed temp path.
public struct FixedTempFileWriter: Sendable {
    public var failAfterBytes: Int?

    public init(failAfterBytes: Int? = nil) {
        self.failAfterBytes = failAfterBytes
    }

    public static func tempURL(for destination: URL) -> URL {
        destination.deletingLastPathComponent()
            .appendingPathComponent("\(destination.lastPathComponent).tmp")
    }

    public func write(data: Data, to url: URL) throws {
        let tempURL = Self.tempURL(for: url)
        let tempPath = tempURL.path
        let flags = O_WRONLY | O_CREAT | O_TRUNC
        let fd = try POSIXSupport.openFileDescriptor(
            path: tempPath,
            flags: flags,
            mode: POSIXSupport.defaultFileMode
        )
        do {
            try POSIXSupport.writeAll(
                fd: fd,
                data: data,
                path: tempPath,
                failAfterBytes: failAfterBytes
            )
            POSIXSupport.closeFileDescriptor(fd)
        } catch {
            POSIXSupport.closeFileDescriptor(fd)
            // Intentionally leave the orphan `.tmp` file (failure-mode demo).
            throw error
        }
        try POSIXSupport.renamePath(from: tempPath, to: url.path)
    }
}
