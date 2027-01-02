/// Design C: Knuth–Morris–Pratt over `[Character]`.
/// Grapheme clusters are never split. Default mode returns overlapping matches in O(n+m).
public enum KMPCharacterSearch {
    public static func buildFailureTable(for pattern: [Character]) -> [Int] {
        if pattern.isEmpty {
            return []
        }
        var table = Array(repeating: 0, count: pattern.count)
        var length = 0
        var index = 1
        while index < pattern.count {
            if pattern[index] == pattern[length] {
                length += 1
                table[index] = length
                index += 1
            } else if length > 0 {
                length = table[length - 1]
            } else {
                table[index] = 0
                index += 1
            }
        }
        return table
    }

    public static func buildFailureTable(for pattern: String) -> [Int] {
        buildFailureTable(for: Array(pattern))
    }

    public static func findAll(
        in text: String,
        pattern: String,
        mode: MatchOverlapMode = .overlapping
    ) throws -> CharacterSearchResult {
        if pattern.isEmpty {
            throw SubstringSearchError.emptyPattern
        }
        let textCharacters = Array(text)
        let patternCharacters = Array(pattern)
        if patternCharacters.count > textCharacters.count {
            return CharacterSearchResult(matches: [], comparisonCount: 0)
        }
        let failureTable = buildFailureTable(for: patternCharacters)
        var matches: [CharacterMatch] = []
        var comparisonCount = 0
        var textIndex = 0
        var patternIndex = 0
        while textIndex < textCharacters.count {
            comparisonCount += 1
            if textCharacters[textIndex] == patternCharacters[patternIndex] {
                textIndex += 1
                patternIndex += 1
                if patternIndex == patternCharacters.count {
                    let start = textIndex - patternIndex
                    matches.append(
                        CharacterMatch(
                            characterOffset: start,
                            characterLength: patternCharacters.count
                        )
                    )
                    switch mode {
                    case .overlapping:
                        patternIndex = failureTable[patternIndex - 1]
                    case .nonOverlapping:
                        patternIndex = 0
                    }
                }
            } else if patternIndex > 0 {
                patternIndex = failureTable[patternIndex - 1]
            } else {
                textIndex += 1
            }
        }
        return CharacterSearchResult(
            matches: matches,
            comparisonCount: comparisonCount
        )
    }
}
