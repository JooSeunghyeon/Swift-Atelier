import Foundation

#if canImport(Glibc)
import Glibc
#elseif canImport(Darwin)
import Darwin
#endif

/// Typed errors for crash-consistent file persistence.
public enum AtomicFileError: Error, Equatable, Sendable {
    case parentDirectoryMissing(path: String)
    case parentIsNotDirectory(path: String)
    case symlinkNotAllowed(path: String)
    case destinationExists(path: String)
    case injectedWriteFailure(afterBytes: Int)
    case posix(operation: String, errnoCode: Int32, path: String)
    case jsonEncodingFailed
    case jsonDecodingFailed

    public var errnoName: String? {
        switch self {
        case let .posix(_, errnoCode, _):
            if let cString = strerror(errnoCode) {
                return String(cString: cString)
            }
            return nil
        default:
            return nil
        }
    }
}
