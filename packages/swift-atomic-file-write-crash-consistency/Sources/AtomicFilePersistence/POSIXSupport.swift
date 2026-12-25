import Foundation

#if canImport(Glibc)
import Glibc
#elseif canImport(Darwin)
import Darwin
#endif

/// Shared POSIX helpers for Linux (Glibc) and Apple (Darwin) platforms.
enum POSIXSupport {
    static let defaultFileMode: mode_t = 0o600
    static let writeChunkSize: Int = 4_096

    static func isSymlink(atPath path: String) throws -> Bool {
        var info = stat()
        let result = lstat(path, &info)
        if result != 0 {
            let code = errno
            if code == ENOENT {
                return false
            }
            throw AtomicFileError.posix(operation: "lstat", errnoCode: code, path: path)
        }
        return (info.st_mode & S_IFMT) == S_IFLNK
    }

    static func fileExists(atPath path: String) -> Bool {
        var info = stat()
        return lstat(path, &info) == 0
    }

    static func permissionBits(atPath path: String) throws -> mode_t {
        var info = stat()
        if lstat(path, &info) != 0 {
            throw AtomicFileError.posix(operation: "lstat", errnoCode: errno, path: path)
        }
        return info.st_mode & 0o777
    }

    static func openFileDescriptor(
        path: String,
        flags: Int32,
        mode: mode_t
    ) throws -> Int32 {
        while true {
            let fd = open(path, flags, mode)
            if fd >= 0 {
                return fd
            }
            let code = errno
            if code == EINTR {
                continue
            }
            throw AtomicFileError.posix(operation: "open", errnoCode: code, path: path)
        }
    }

    static func closeFileDescriptor(_ fd: Int32) {
        while true {
            if close(fd) == 0 {
                return
            }
            if errno != EINTR {
                return
            }
        }
    }

    static func fsyncFileDescriptor(_ fd: Int32, path: String) throws {
        while true {
            if fsync(fd) == 0 {
                return
            }
            let code = errno
            if code == EINTR {
                continue
            }
            throw AtomicFileError.posix(operation: "fsync", errnoCode: code, path: path)
        }
    }

    static func writeAll(
        fd: Int32,
        data: Data,
        path: String,
        failAfterBytes: Int?
    ) throws {
        if data.isEmpty {
            if let limit = failAfterBytes, limit < 0 {
                throw AtomicFileError.injectedWriteFailure(afterBytes: 0)
            }
            return
        }
        var offset = 0
        let total = data.count
        while offset < total {
            if let limit = failAfterBytes, offset >= limit {
                throw AtomicFileError.injectedWriteFailure(afterBytes: offset)
            }
            let remaining: Int
            if let limit = failAfterBytes {
                remaining = min(writeChunkSize, limit - offset, total - offset)
                if remaining <= 0 {
                    throw AtomicFileError.injectedWriteFailure(afterBytes: offset)
                }
            } else {
                remaining = min(writeChunkSize, total - offset)
            }
            let written = data.withUnsafeBytes { (buffer: UnsafeRawBufferPointer) -> Int in
                guard let base = buffer.baseAddress else {
                    return -1
                }
                return write(fd, base.advanced(by: offset), remaining)
            }
            if written < 0 {
                let code = errno
                if code == EINTR {
                    continue
                }
                throw AtomicFileError.posix(operation: "write", errnoCode: code, path: path)
            }
            if written == 0 {
                throw AtomicFileError.posix(operation: "write", errnoCode: EIO, path: path)
            }
            offset += written
            if let limit = failAfterBytes, offset >= limit, offset < total {
                throw AtomicFileError.injectedWriteFailure(afterBytes: offset)
            }
        }
    }

    static func unlinkPath(_ path: String) {
        while true {
            if unlink(path) == 0 || errno == ENOENT {
                return
            }
            if errno != EINTR {
                return
            }
        }
    }

    static func renamePath(from source: String, to destination: String) throws {
        while true {
            if rename(source, destination) == 0 {
                return
            }
            let code = errno
            if code == EINTR {
                continue
            }
            throw AtomicFileError.posix(operation: "rename", errnoCode: code, path: destination)
        }
    }

    static func fsyncDirectory(atPath path: String) throws {
        let flags: Int32
        #if os(Linux)
        flags = O_RDONLY | O_DIRECTORY
        #else
        flags = O_RDONLY
        #endif
        let fd = try openFileDescriptor(path: path, flags: flags, mode: 0)
        defer {
            closeFileDescriptor(fd)
        }
        try fsyncFileDescriptor(fd, path: path)
    }

    static func countMatchingFiles(inDirectory directory: String, suffix: String) throws -> Int {
        let contents = try FileManager.default.contentsOfDirectory(atPath: directory)
        return contents.filter { name in
            name.hasSuffix(suffix) || name.contains(".tmp")
        }.count
    }

    static func countTempArtifacts(inDirectory directory: String, targetName: String) throws -> Int {
        let contents = try FileManager.default.contentsOfDirectory(atPath: directory)
        return contents.filter { name in
            name == "\(targetName).tmp" || name.hasPrefix(".\(targetName).tmp.")
        }.count
    }
}
