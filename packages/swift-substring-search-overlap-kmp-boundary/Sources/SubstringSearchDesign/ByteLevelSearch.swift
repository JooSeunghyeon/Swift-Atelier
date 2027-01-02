/// Design B: brute-force O(n·m) scan over UTF-8 bytes.
/// Can report matches that begin inside a grapheme cluster or end mid-Character.
public enum ByteLevelSearch {
    public static func findAll(in text: String, pattern: String) -> ByteSearchResult {
        let textBytes = Array(text.utf8)
        let patternBytes = Array(pattern.utf8)
        let characterSpans = buildCharacterByteSpans(for: text)
        if patternBytes.isEmpty {
            return ByteSearchResult(
                matches: [],
                comparisonCount: 0,
                textByteCount: textBytes.count,
                textCharacterCount: text.count
            )
        }
        var matches: [ByteMatch] = []
        var comparisonCount = 0
        let lastStart = textBytes.count - patternBytes.count
        if lastStart < 0 {
            return ByteSearchResult(
                matches: [],
                comparisonCount: 0,
                textByteCount: textBytes.count,
                textCharacterCount: text.count
            )
        }
        var start = 0
        while start <= lastStart {
            var matched = true
            var offset = 0
            while offset < patternBytes.count {
                comparisonCount += 1
                if textBytes[start + offset] != patternBytes[offset] {
                    matched = false
                    break
                }
                offset += 1
            }
            if matched {
                let end = start + patternBytes.count
                let boundary = classifyBoundary(
                    byteStart: start,
                    byteEnd: end,
                    spans: characterSpans
                )
                matches.append(
                    ByteMatch(
                        byteOffset: start,
                        byteLength: patternBytes.count,
                        splitsCharacter: boundary.splitsCharacter,
                        characterOffsetIfAligned: boundary.characterOffsetIfAligned
                    )
                )
            }
            start += 1
        }
        return ByteSearchResult(
            matches: matches,
            comparisonCount: comparisonCount,
            textByteCount: textBytes.count,
            textCharacterCount: text.count
        )
    }

    public static func measureQuadraticWorstCase(
        textACount: Int,
        patternACount: Int
    ) -> ByteSearchResult {
        precondition(textACount >= 0)
        precondition(patternACount >= 0)
        let text = String(repeating: "a", count: textACount) + "b"
        let pattern = String(repeating: "a", count: patternACount) + "b"
        return findAll(in: text, pattern: pattern)
    }

    private struct CharacterByteSpan {
        let characterOffset: Int
        let byteStart: Int
        let byteEnd: Int
    }

    private struct BoundaryClassification {
        let splitsCharacter: Bool
        let characterOffsetIfAligned: Int?
    }

    private static func buildCharacterByteSpans(for text: String) -> [CharacterByteSpan] {
        var spans: [CharacterByteSpan] = []
        var byteCursor = 0
        var characterOffset = 0
        for character in text {
            let byteLength = Array(String(character).utf8).count
            spans.append(
                CharacterByteSpan(
                    characterOffset: characterOffset,
                    byteStart: byteCursor,
                    byteEnd: byteCursor + byteLength
                )
            )
            byteCursor += byteLength
            characterOffset += 1
        }
        return spans
    }

    private static func classifyBoundary(
        byteStart: Int,
        byteEnd: Int,
        spans: [CharacterByteSpan]
    ) -> BoundaryClassification {
        guard let startSpan = spans.first(where: { byteStart >= $0.byteStart && byteStart < $0.byteEnd }) else {
            return BoundaryClassification(splitsCharacter: false, characterOffsetIfAligned: nil)
        }
        let startsOnBoundary = byteStart == startSpan.byteStart
        let endsOnBoundary = spans.contains(where: { $0.byteEnd == byteEnd }) || byteEnd == (spans.last?.byteEnd ?? 0)
        let endsInsideSpan = spans.contains(where: { byteEnd > $0.byteStart && byteEnd < $0.byteEnd })
        let startsInsideSpan = byteStart > startSpan.byteStart
        let splitsCharacter = startsInsideSpan || endsInsideSpan || (startsOnBoundary && !endsOnBoundary)
        let alignedOffset = startsOnBoundary && endsOnBoundary ? startSpan.characterOffset : nil
        return BoundaryClassification(
            splitsCharacter: splitsCharacter,
            characterOffsetIfAligned: alignedOffset
        )
    }
}
