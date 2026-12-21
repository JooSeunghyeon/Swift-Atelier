import Foundation

/// Modes accepted by the `BinaryAlignmentProbe` executable.
public enum AlignmentProbeMode: String, Sendable {
    case load
    case loadUnaligned
}

public struct ProbeResult: Equatable, Sendable {
    public let exitCode: Int32
    public let standardOutput: String
    public let standardError: String

    public init(exitCode: Int32, standardOutput: String, standardError: String) {
        self.exitCode = exitCode
        self.standardOutput = standardOutput
        self.standardError = standardError
    }

    public var didSucceed: Bool {
        exitCode == 0
    }
}

public enum ProbeRunnerError: Error, Equatable, Sendable {
    case executableNotFound
    case launchFailed(String)
}

/// Locates and runs `BinaryAlignmentProbe` via `Foundation.Process`
/// so misaligned `load` traps stay outside the test/demo process.
public enum ProbeRunner {
    public static let executableName = "BinaryAlignmentProbe"

    public static func locateExecutable(
        startingAt filePath: String = #filePath
    ) throws -> URL {
        let fileURL = URL(fileURLWithPath: filePath)
        var directory = fileURL.deletingLastPathComponent()
        let fileManager = FileManager.default
        while directory.path != "/" {
            let candidates = candidatePaths(relativeTo: directory)
            for candidate in candidates {
                if fileManager.isExecutableFile(atPath: candidate.path) {
                    return candidate
                }
            }
            let parent = directory.deletingLastPathComponent()
            if parent.path == directory.path {
                break
            }
            directory = parent
        }
        throw ProbeRunnerError.executableNotFound
    }

    public static func run(
        mode: AlignmentProbeMode,
        executableURL: URL? = nil
    ) throws -> ProbeResult {
        let url = try executableURL ?? locateExecutable()
        let process = Process()
        process.executableURL = url
        process.arguments = [mode.rawValue]
        let stdoutPipe = Pipe()
        let stderrPipe = Pipe()
        process.standardOutput = stdoutPipe
        process.standardError = stderrPipe
        do {
            try process.run()
        } catch {
            throw ProbeRunnerError.launchFailed(String(describing: error))
        }
        process.waitUntilExit()
        let stdoutData = stdoutPipe.fileHandleForReading.readDataToEndOfFile()
        let stderrData = stderrPipe.fileHandleForReading.readDataToEndOfFile()
        let stdout = String(data: stdoutData, encoding: .utf8) ?? ""
        let stderr = String(data: stderrData, encoding: .utf8) ?? ""
        return ProbeResult(
            exitCode: process.terminationStatus,
            standardOutput: stdout,
            standardError: stderr
        )
    }

    private static func candidatePaths(relativeTo packageRoot: URL) -> [URL] {
        let buildRoot = packageRoot.appendingPathComponent(".build")
        let names = [
            "debug/\(executableName)",
            "release/\(executableName)",
            "x86_64-unknown-linux-gnu/debug/\(executableName)",
            "x86_64-unknown-linux-gnu/release/\(executableName)",
            "aarch64-unknown-linux-gnu/debug/\(executableName)",
            "aarch64-unknown-linux-gnu/release/\(executableName)",
            "arm64-apple-macosx/debug/\(executableName)",
            "arm64-apple-macosx/release/\(executableName)",
            "x86_64-apple-macosx/debug/\(executableName)",
            "x86_64-apple-macosx/release/\(executableName)"
        ]
        return names.map { buildRoot.appendingPathComponent($0) }
    }
}
