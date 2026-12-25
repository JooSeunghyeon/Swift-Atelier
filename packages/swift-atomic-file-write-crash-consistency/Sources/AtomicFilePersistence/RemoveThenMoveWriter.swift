import Foundation

#if canImport(Glibc)
import Glibc
#elseif canImport(Darwin)
import Darwin
#endif

/// Naive writer: writes to a temp path, removes the destination, then moves.
/// Failure between remove and move leaves no file (`ENOENT`).
/// Also demonstrates that `FileManager.moveItem` fails when the destination exists.
public struct RemoveThenMoveWriter: Sendable {
    public var failAfterBytes: Int?
    public var failAfterRemove: Bool
    public var useFileManagerMoveWithoutReplace: Bool

    public init(
        failAfterBytes: Int? = nil,
        failAfterRemove: Bool = false,
        useFileManagerMoveWithoutReplace: Bool = false
    ) {
        self.failAfterBytes = failAfterBytes
        self.failAfterRemove = failAfterRemove
        self.useFileManagerMoveWithoutReplace = useFileManagerMoveWithoutReplace
    }

    public func write(data: Data, to url: URL) throws {
        let parent = url.deletingLastPathComponent()
        let tempURL = parent.appendingPathComponent("\(url.lastPathComponent).staging-\(UUID().uuidString)")
        let tempPath = tempURL.path
        let destinationPath = url.path
        let flags = O_WRONLY | O_CREAT | O_EXCL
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
            POSIXSupport.unlinkPath(tempPath)
            throw error
        }
        if useFileManagerMoveWithoutReplace {
            do {
                try FileManager.default.moveItem(at: tempURL, to: url)
                return
            } catch {
                POSIXSupport.unlinkPath(tempPath)
                throw error
            }
        }
        if FileManager.default.fileExists(atPath: destinationPath) {
            try FileManager.default.removeItem(at: url)
        }
        if failAfterRemove {
            POSIXSupport.unlinkPath(tempPath)
            throw AtomicFileError.injectedWriteFailure(afterBytes: data.count)
        }
        try POSIXSupport.renamePath(from: tempPath, to: destinationPath)
    }
}
