import Foundation

#if canImport(Glibc)
import Glibc
#elseif canImport(Darwin)
import Darwin
#endif

/// Shared helpers for demos, benches, and tests.
public enum ProbeHelpers {
    public struct Snapshot: Codable, Equatable, Sendable {
        public var version: Int
        public var label: String
        public var payload: String

        public init(version: Int, label: String, payload: String) {
            self.version = version
            self.label = label
            self.payload = payload
        }
    }

    public static func makeTemporaryDirectory(prefix: String) throws -> URL {
        let base = FileManager.default.temporaryDirectory
        let url = base.appendingPathComponent("\(prefix)-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    public static func encodeSnapshot(_ snapshot: Snapshot) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        return try encoder.encode(snapshot)
    }

    public static func decodeSnapshot(from data: Data) -> Snapshot? {
        try? JSONDecoder().decode(Snapshot.self, from: data)
    }

    public static func isValidJSON(at url: URL) -> Bool {
        guard let data = try? Data(contentsOf: url) else {
            return false
        }
        return decodeSnapshot(from: data) != nil
    }

    public static func fileByteCount(at url: URL) -> Int {
        guard let data = try? Data(contentsOf: url) else {
            return -1
        }
        return data.count
    }

    public static func fileExists(at url: URL) -> Bool {
        FileManager.default.fileExists(atPath: url.path)
    }

    public static func countOrphanTemps(in directory: URL, targetName: String) throws -> Int {
        try POSIXSupport.countTempArtifacts(
            inDirectory: directory.path,
            targetName: targetName
        )
    }

    public static func isSymlink(at url: URL) throws -> Bool {
        try POSIXSupport.isSymlink(atPath: url.path)
    }

    public static func permissionBits(at url: URL) throws -> mode_t {
        try POSIXSupport.permissionBits(atPath: url.path)
    }

    public static func makePayload(size: Int, seed: UInt8) -> Data {
        var bytes = [UInt8](repeating: 0, count: size)
        var index = 0
        while index < size {
            bytes[index] = UInt8((Int(seed) + index) % 256)
            index += 1
        }
        return Data(bytes)
    }

    /// Concurrent reader/writer torn-read probe.
    public static func measureTornReads(
        writer: @escaping @Sendable (Data, URL) throws -> Void,
        destination: URL,
        overwriteCount: Int,
        initial: Snapshot
    ) throws -> Int {
        let initialData = try encodeSnapshot(initial)
        try writer(initialData, destination)
        let state = TornReadState()
        let group = DispatchGroup()
        let queue = DispatchQueue(label: "atomic-file.torn-read", attributes: .concurrent)
        group.enter()
        queue.async {
            defer {
                group.leave()
            }
            while true {
                if state.shouldStop() {
                    break
                }
                guard let data = try? Data(contentsOf: destination) else {
                    continue
                }
                if decodeSnapshot(from: data) == nil {
                    state.incrementTorn()
                }
            }
        }
        var version = 0
        while version < overwriteCount {
            version += 1
            let next = Snapshot(
                version: version,
                label: "overwrite",
                payload: String(repeating: "x", count: 64)
            )
            let data = try encodeSnapshot(next)
            try writer(data, destination)
        }
        state.requestStop()
        group.wait()
        return state.tornCount()
    }
}

/// Shared mutable counters for concurrent torn-read probes (Swift 6 Sendable).
final class TornReadState: @unchecked Sendable {
    private let lock = NSLock()
    private var stopFlag: Bool = false
    private var torn: Int = 0

    func shouldStop() -> Bool {
        lock.lock()
        defer { lock.unlock() }
        return stopFlag
    }

    func requestStop() {
        lock.lock()
        stopFlag = true
        lock.unlock()
    }

    func incrementTorn() {
        lock.lock()
        torn += 1
        lock.unlock()
    }

    func tornCount() -> Int {
        lock.lock()
        defer { lock.unlock() }
        return torn
    }
}
