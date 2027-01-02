/// Character-level brute-force overlapping search used as a deterministic oracle for KMP.
public enum BruteForceCharacterSearch {
    public static func findAllOverlapping(
        in text: String,
        pattern: String
    ) throws -> CharacterSearchResult {
        if pattern.isEmpty {
            throw SubstringSearchError.emptyPattern
        }
        let textCharacters = Array(text)
        let patternCharacters = Array(pattern)
        if patternCharacters.isEmpty || patternCharacters.count > textCharacters.count {
            return CharacterSearchResult(matches: [], comparisonCount: 0)
        }
        var matches: [CharacterMatch] = []
        var comparisonCount = 0
        let lastStart = textCharacters.count - patternCharacters.count
        var start = 0
        while start <= lastStart {
            var matched = true
            var offset = 0
            while offset < patternCharacters.count {
                comparisonCount += 1
                if textCharacters[start + offset] != patternCharacters[offset] {
                    matched = false
                    break
                }
                offset += 1
            }
            if matched {
                matches.append(
                    CharacterMatch(
                        characterOffset: start,
                        characterLength: patternCharacters.count
                    )
                )
            }
            start += 1
        }
        return CharacterSearchResult(
            matches: matches,
            comparisonCount: comparisonCount
        )
    }
}
