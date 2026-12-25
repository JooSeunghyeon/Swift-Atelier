import Foundation

#if canImport(Glibc)
import Glibc
#elseif canImport(Darwin)
import Darwin
#endif

/// Controls how an existing symlink at the destination is treated.
public enum SymlinkPolicy: Sendable, Equatable {
    /// Reject the write when the destination path is a symlink (`lstat`).
    case rejectSymlink
    /// Allow `rename(2)` to replace a symlink at the destination path.
    case replaceSymlink
}

/// Controls how durable the write is before returning successfully.
public enum DurabilityPolicy: Sendable, Equatable {
    /// `fsync` the file, then `fsync` the parent directory after `rename`.
    case fsyncFileAndDirectory
    /// `fsync` the file only; skip directory `fsync`.
    case fsyncFileOnly
    /// Skip all `fsync` calls (fastest; weakest crash durability).
    case noFsync
}
