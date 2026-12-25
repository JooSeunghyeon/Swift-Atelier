import Foundation

#if canImport(Glibc)
import Glibc
#elseif canImport(Darwin)
import Darwin
#endif

/// Crash-consistent atomic file store.
///
/// Writes to a unique temp file in the same parent directory (`O_EXCL | O_NOFOLLOW`),
/// optionally `fsync`s, then atomically replaces the destination with `rename(2)`.
/// Any error before `rename` completes unlinks the temp file (zero orphans).
public struct AtomicFileStore: Sendable {
    public var symlinkPolicy: SymlinkPolicy
    public var durabilityPolicy: DurabilityPolicy
    public var permissions: mode_t
    public var failAfterBytes: Int?

    public init(
        symlinkPolicy: SymlinkPolicy = .rejectSymlink,
        durabilityPolicy: DurabilityPolicy = .fsyncFileAndDirectory,
        permissions: mode_t = 0o600,
        failAfterBytes: Int? = nil
    ) {
        self.symlinkPolicy = symlinkPolicy
        self.durabilityPolicy = durabilityPolicy
        self.permissions = permissions
        self.failAfterBytes = failAfterBytes
    }

    public func write(data: Data, to url: URL) throws {
        let destinationPath = url.path
        let parentURL = url.deletingLastPathComponent()
        let parentPath = parentURL.path
        try validateParentDirectory(at: parentPath)
        try validateDestination(at: destinationPath)
        let tempName = ".\(url.lastPathComponent).tmp.\(UUID().uuidString)"
        let tempURL = parentURL.appendingPathComponent(tempName)
        let tempPath = tempURL.path
        let openFlags = O_WRONLY | O_CREAT | O_EXCL | O_NOFOLLOW
        let fd = try POSIXSupport.openFileDescriptor(
            path: tempPath,
            flags: openFlags,
            mode: permissions
        )
        var didRename = false
        defer {
            if !didRename {
                POSIXSupport.unlinkPath(tempPath)
            }
        }
        do {
            try POSIXSupport.writeAll(
                fd: fd,
                data: data,
                path: tempPath,
                failAfterBytes: failAfterBytes
            )
            switch durabilityPolicy {
            case .fsyncFileAndDirectory, .fsyncFileOnly:
                try POSIXSupport.fsyncFileDescriptor(fd, path: tempPath)
            case .noFsync:
                break
            }
            POSIXSupport.closeFileDescriptor(fd)
        } catch {
            POSIXSupport.closeFileDescriptor(fd)
            throw error
        }
        try POSIXSupport.renamePath(from: tempPath, to: destinationPath)
        didRename = true
        if durabilityPolicy == .fsyncFileAndDirectory {
            try POSIXSupport.fsyncDirectory(atPath: parentPath)
        }
    }

    public func writeJSON<T: Encodable>(_ value: T, to url: URL) throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        guard let data = try? encoder.encode(value) else {
            throw AtomicFileError.jsonEncodingFailed
        }
        try write(data: data, to: url)
    }

    public func readJSON<T: Decodable>(_ type: T.Type, from url: URL) throws -> T {
        let data = try Data(contentsOf: url)
        let decoder = JSONDecoder()
        guard let value = try? decoder.decode(type, from: data) else {
            throw AtomicFileError.jsonDecodingFailed
        }
        return value
    }

    public func readData(from url: URL) throws -> Data {
        try Data(contentsOf: url)
    }

    private func validateParentDirectory(at path: String) throws {
        var info = stat()
        if lstat(path, &info) != 0 {
            let code = errno
            if code == ENOENT {
                throw AtomicFileError.parentDirectoryMissing(path: path)
            }
            throw AtomicFileError.posix(operation: "lstat", errnoCode: code, path: path)
        }
        if (info.st_mode & S_IFMT) != S_IFDIR {
            throw AtomicFileError.parentIsNotDirectory(path: path)
        }
    }

    private func validateDestination(at path: String) throws {
        var info = stat()
        let result = lstat(path, &info)
        if result != 0 {
            let code = errno
            if code == ENOENT {
                return
            }
            throw AtomicFileError.posix(operation: "lstat", errnoCode: code, path: path)
        }
        let isLink = (info.st_mode & S_IFMT) == S_IFLNK
        if isLink && symlinkPolicy == .rejectSymlink {
            throw AtomicFileError.symlinkNotAllowed(path: path)
        }
    }
}
