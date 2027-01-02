import Foundation

/// Design A: repeatedly call Foundation `range(of:)` and resume from the END of each match.
/// Overlapping occurrences are therefore missed. Empty-pattern policy is explicit.
public enum NaiveRestartSearch {
    public static func findAll(
        in text: String,
        pattern: String,
        emptyPatternPolicy: EmptyPatternPolicy = .guardReturnEmpty
    ) throws -> CharacterSearchResult {
        if pattern.isEmpty {
            switch emptyPatternPolicy {
            case .foundationAsIs:
                return findWithFoundationRestart(in: text, pattern: pattern)
            case .guardReturnEmpty:
                return CharacterSearchResult(matches: [])
            case .guardThrow:
                throw SubstringSearchError.emptyPattern
            case .unguardedInfiniteRisk(let iterationCap):
                return runUnguardedEmptyPatternRisk(in: text, iterationCap: iterationCap)
            }
        }
        return findWithFoundationRestart(in: text, pattern: pattern)
    }

    public static func findAllAllowingEmptyAsFoundation(
        in text: String,
        pattern: String
    ) -> CharacterSearchResult {
        findWithFoundationRestart(in: text, pattern: pattern)
    }

    private static func findWithFoundationRestart(
        in text: String,
        pattern: String
    ) -> CharacterSearchResult {
        var matches: [CharacterMatch] = []
        var searchStart = text.startIndex
        let patternCharacterCount = pattern.count
        while searchStart <= text.endIndex {
            guard let range = text.range(of: pattern, range: searchStart..<text.endIndex) else {
                break
            }
            let offset = text.distance(from: text.startIndex, to: range.lowerBound)
            matches.append(
                CharacterMatch(
                    characterOffset: offset,
                    characterLength: patternCharacterCount
                )
            )
            if range.lowerBound == range.upperBound {
                // Empty match makes no progress when resuming from upperBound.
                break
            }
            searchStart = range.upperBound
        }
        return CharacterSearchResult(matches: matches)
    }

    /// Models the classic "resume from match.end" bug for empty patterns:
    /// each empty match has lowerBound == upperBound, so the cursor never advances.
    private static func runUnguardedEmptyPatternRisk(
        in text: String,
        iterationCap: Int
    ) -> CharacterSearchResult {
        precondition(iterationCap > 0)
        var matches: [CharacterMatch] = []
        var cursor = text.startIndex
        var iterations = 0
        var stoppedByCap = false
        while cursor <= text.endIndex {
            iterations += 1
            if iterations > iterationCap {
                stoppedByCap = true
                break
            }
            let offset = text.distance(from: text.startIndex, to: cursor)
            matches.append(CharacterMatch(characterOffset: offset, characterLength: 0))
            let matchEnd = cursor
            cursor = matchEnd
        }
        return CharacterSearchResult(
            matches: matches,
            stoppedByIterationCap: stoppedByCap
        )
    }
}
