import BinaryBufferParsing

@main
struct BinaryParsingBench {
    static func main() {
        print("=== BinaryBufferParsing 벤치 (ContinuousClock, 비결정) ===\n")
        print("환경마다 수치가 달라진다. 크기 순서만 참고한다.\n")

        let frameCount = 50_000
        let rounds = 5
        let payload: [UInt8] = [0x10, 0x20, 0x30, 0x40, 0x50, 0x60, 0x70, 0x80]
        let encoded = FrameFixtures.encodeFrame(
            tag: BinaryFrame.supportedTag,
            sequence: 99,
            payload: payload
        )

        let unalignedMedian = measureMedian(rounds: rounds) {
            var index = 0
            while index < frameCount {
                let parsed = try! BinaryFrameReader.parseFrame(
                    from: encoded,
                    strategy: .loadUnaligned
                )
                precondition(parsed.payload.count == payload.count)
                index += 1
            }
        }
        print("BinaryFrameReader loadUnaligned \(frameCount)회, \(rounds)회 중앙값")
        print("  \(formatDuration(unalignedMedian))")

        let bitShiftMedian = measureMedian(rounds: rounds) {
            var index = 0
            while index < frameCount {
                let parsed = try! BitShiftAssembler.parseFrame(from: encoded)
                precondition(parsed.payload.count == payload.count)
                index += 1
            }
        }
        print("BitShiftAssembler \(frameCount)회, \(rounds)회 중앙값")
        print("  \(formatDuration(bitShiftMedian))")

        let directMedian = measureMedian(rounds: rounds) {
            var index = 0
            while index < frameCount {
                let parsed = try! DirectUnalignedLoader.parseFrame(from: encoded)
                precondition(parsed.payload.count == payload.count)
                index += 1
            }
        }
        print("DirectUnalignedLoader \(frameCount)회, \(rounds)회 중앙값")
        print("  \(formatDuration(directMedian))")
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
