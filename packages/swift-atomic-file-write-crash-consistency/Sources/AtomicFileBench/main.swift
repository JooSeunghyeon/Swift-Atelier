import Foundation
import AtomicFilePersistence

@main
struct AtomicFileBench {
    static func main() {
        print("=== AtomicFilePersistence 벤치 (ContinuousClock, 비결정) ===\n")
        print("환경마다 수치가 달라진다. 크기 순서만 참고한다.\n")
        do {
            try run()
        } catch {
            print("BENCH_FAILED: \(error)")
            exit(1)
        }
    }

    static func run() throws {
        let root = try ProbeHelpers.makeTemporaryDirectory(prefix: "atomic-bench")
        defer {
            try? FileManager.default.removeItem(at: root)
        }
        let iterations = 200
        let payload = ProbeHelpers.makePayload(size: 4_096, seed: 0xA5)
        print("iterations=\(iterations) payloadBytes=\(payload.count)\n")

        let inPlaceURL = root.appendingPathComponent("inplace.bin")
        let inPlace = try measure(iterations: iterations) {
            try InPlaceFileWriter().write(data: payload, to: inPlaceURL)
        }
        printResult(name: "InPlaceFileWriter", result: inPlace)

        let dataAtomicURL = root.appendingPathComponent("data-atomic.bin")
        let dataAtomic = try measure(iterations: iterations) {
            try payload.write(to: dataAtomicURL, options: .atomic)
        }
        printResult(name: "Data.write(options: .atomic)", result: dataAtomic)

        let noFsyncURL = root.appendingPathComponent("atomic-nofsync.bin")
        let noFsync = try measure(iterations: iterations) {
            try AtomicFileStore(durabilityPolicy: .noFsync).write(data: payload, to: noFsyncURL)
        }
        printResult(name: "AtomicFileStore(.noFsync)", result: noFsync)

        let fullFsyncURL = root.appendingPathComponent("atomic-fsync.bin")
        let fullFsync = try measure(iterations: iterations) {
            try AtomicFileStore(durabilityPolicy: .fsyncFileAndDirectory)
                .write(data: payload, to: fullFsyncURL)
        }
        printResult(name: "AtomicFileStore(.fsyncFileAndDirectory)", result: fullFsync)
    }

    struct BenchResult {
        var elapsedMilliseconds: Double
        var opsPerSecond: Double
    }

    static func measure(iterations: Int, body: () throws -> Void) rethrows -> BenchResult {
        let clock = ContinuousClock()
        // Warmup
        try body()
        let start = clock.now
        var index = 0
        while index < iterations {
            try body()
            index += 1
        }
        let end = clock.now
        let duration = start.duration(to: end)
        let ms = durationToMilliseconds(duration)
        let ops = ms > 0 ? (Double(iterations) * 1_000.0) / ms : 0
        return BenchResult(elapsedMilliseconds: ms, opsPerSecond: ops)
    }

    static func durationToMilliseconds(_ duration: Duration) -> Double {
        let components = duration.components
        let seconds = Double(components.seconds)
        let attoseconds = Double(components.attoseconds)
        return (seconds * 1_000.0) + (attoseconds / 1_000_000_000_000_000.0)
    }

    static func printResult(name: String, result: BenchResult) {
        let ms = String(format: "%.3f", result.elapsedMilliseconds)
        let ops = String(format: "%.1f", result.opsPerSecond)
        print("\(name)")
        print("  elapsed_ms=\(ms) ops_per_sec=\(ops)")
    }
}
