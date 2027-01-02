import SubstringSearchDesign

@main
struct SubstringSearchBench {
    static func main() {
        print("=== SubstringSearchDesign 벤치 (ContinuousClock, release) ===\n")
        print("ms는 머신 의존. comparison count는 결정적이다.\n")

        let sizes = [10_000, 100_000]
        let patternACount = 64
        let seed: UInt64 = 20_270_102

        for size in sizes {
            print("## size=\(size) (Character 기준)")
            let worstText = Scenarios.makeWorstCaseText(aCount: size - 1)
            let worstPattern = Scenarios.makeWorstCasePattern(aCount: patternACount)
            let randomText = Scenarios.makeRandomASCIIText(length: size, seed: seed &+ UInt64(size))
            let randomPattern = Scenarios.makeRandomASCIIText(length: 16, seed: seed ^ UInt64(size))

            let byteWorst = measureByte(text: worstText, pattern: worstPattern)
            let kmpWorst = measureKMP(text: worstText, pattern: worstPattern)
            let byteRandom = measureByte(text: randomText, pattern: randomPattern)
            let kmpRandom = measureKMP(text: randomText, pattern: randomPattern)
            let naiveRandom = measureNaive(text: randomText, pattern: randomPattern)

            print("worst ByteLevel:  \(formatMs(byteWorst.ms)) ms  comparisons=\(byteWorst.comparisons) matches=\(byteWorst.matches)")
            print("worst KMP:        \(formatMs(kmpWorst.ms)) ms  comparisons=\(kmpWorst.comparisons) matches=\(kmpWorst.matches)")
            print("random ByteLevel: \(formatMs(byteRandom.ms)) ms  comparisons=\(byteRandom.comparisons) matches=\(byteRandom.matches)")
            print("random KMP:       \(formatMs(kmpRandom.ms)) ms  comparisons=\(kmpRandom.comparisons) matches=\(kmpRandom.matches)")
            print("random Naive:     \(formatMs(naiveRandom.ms)) ms  matches=\(naiveRandom.matches)")
            print("")
        }
    }

    struct TimedResult {
        let ms: Double
        let comparisons: Int
        let matches: Int
    }

    static func measureByte(text: String, pattern: String) -> TimedResult {
        let clock = ContinuousClock()
        let start = clock.now
        let result = ByteLevelSearch.findAll(in: text, pattern: pattern)
        let end = clock.now
        return TimedResult(
            ms: durationToMilliseconds(start.duration(to: end)),
            comparisons: result.comparisonCount,
            matches: result.matches.count
        )
    }

    static func measureKMP(text: String, pattern: String) -> TimedResult {
        let clock = ContinuousClock()
        let start = clock.now
        let result = try! KMPCharacterSearch.findAll(in: text, pattern: pattern)
        let end = clock.now
        return TimedResult(
            ms: durationToMilliseconds(start.duration(to: end)),
            comparisons: result.comparisonCount,
            matches: result.matches.count
        )
    }

    static func measureNaive(text: String, pattern: String) -> TimedResult {
        let clock = ContinuousClock()
        let start = clock.now
        let result = try! NaiveRestartSearch.findAll(in: text, pattern: pattern)
        let end = clock.now
        return TimedResult(
            ms: durationToMilliseconds(start.duration(to: end)),
            comparisons: 0,
            matches: result.matches.count
        )
    }

    static func formatMs(_ value: Double) -> String {
        let millis = Int(value)
        let frac = Int((value - Double(millis)) * 1_000.0)
        let clampedFrac = frac < 0 ? 0 : (frac > 999 ? 999 : frac)
        let fracText: String
        if clampedFrac < 10 {
            fracText = "00\(clampedFrac)"
        } else if clampedFrac < 100 {
            fracText = "0\(clampedFrac)"
        } else {
            fracText = "\(clampedFrac)"
        }
        return "\(millis).\(fracText)"
    }

    static func durationToMilliseconds(_ duration: Duration) -> Double {
        let components = duration.components
        let seconds = Double(components.seconds)
        let attoseconds = Double(components.attoseconds)
        return (seconds * 1_000.0) + (attoseconds / 1_000_000_000_000_000.0)
    }
}
