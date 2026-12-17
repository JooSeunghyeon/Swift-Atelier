import DeinitTeardown

@main
struct DeinitTeardownBench {
    static func main() {
        print("=== DeinitTeardown 벤치 (ContinuousClock, 비결정) ===\n")
        print("환경마다 수치가 달라진다. 크기 순서만 참고한다.\n")

        let iterativeNodeCount = 1_000_000
        let arenaNodeCount = 1_000_000
        let recursiveSafeCount = 10_000
        let rounds = 5

        let iterativeMedian = measureMedian(rounds: rounds) {
            _ = ChainBuilders.measureIterativeRelease(length: iterativeNodeCount)
        }
        print("IterativeChainNode 생성+해제 \(iterativeNodeCount)개, \(rounds)회 중앙값")
        print("  \(formatDuration(iterativeMedian))")

        let arenaMedian = measureMedian(rounds: rounds) {
            var arena = ArenaLinkedList<Int>()
            var index = 0
            while index < arenaNodeCount {
                arena.pushFront(index)
                index += 1
            }
            _ = arena.count
            arena = ArenaLinkedList<Int>()
        }
        print("ArenaLinkedList 생성+해제 \(arenaNodeCount)개, \(rounds)회 중앙값")
        print("  \(formatDuration(arenaMedian))")

        let recursiveMedian = measureMedian(rounds: rounds) {
            _ = ChainBuilders.measureRecursiveRelease(length: recursiveSafeCount)
        }
        print("RecursiveChainNode 생성+해제 \(recursiveSafeCount)개만 측정 (대량은 스택 오버플로)")
        print("  \(formatDuration(recursiveMedian))")
        print("\n참고: RecursiveChainNode 1_000_000개는 크래시하므로 벤치에서 제외한다.")
    }

    static func measureMedian(rounds: Int, body: () -> Void) -> Duration {
        let clock = ContinuousClock()
        body()
        var samples: [Duration] = []
        var round = 0
        while round < rounds {
            let elapsed = clock.measure(body)
            samples.append(elapsed)
            round += 1
        }
        samples.sort()
        return samples[samples.count / 2]
    }

    static func formatDuration(_ duration: Duration) -> String {
        let components = duration.components
        let totalMicroseconds =
            components.seconds * 1_000_000
            + components.attoseconds / 1_000_000_000_000
        let wholeSeconds = totalMicroseconds / 1_000_000
        var fraction = totalMicroseconds % 1_000_000
        if fraction < 0 {
            fraction = -fraction
        }
        let padded = padLeft(String(fraction), width: 6, pad: "0")
        return "\(wholeSeconds).\(padded) s"
    }

    static func padLeft(_ text: String, width: Int, pad: String) -> String {
        if text.count >= width {
            return text
        }
        var result = text
        while result.count < width {
            result = pad + result
        }
        return result
    }
}
