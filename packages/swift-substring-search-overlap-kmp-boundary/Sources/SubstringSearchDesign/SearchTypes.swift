/// Shared result and policy types for substring search design comparison.

public struct CharacterMatch: Equatable, Sendable {
    public let characterOffset: Int
    public let characterLength: Int

    public init(characterOffset: Int, characterLength: Int) {
        self.characterOffset = characterOffset
        self.characterLength = characterLength
    }
}

public struct ByteMatch: Equatable, Sendable {
    public let byteOffset: Int
    public let byteLength: Int
    public let splitsCharacter: Bool
    public let characterOffsetIfAligned: Int?

    public init(
        byteOffset: Int,
        byteLength: Int,
        splitsCharacter: Bool,
        characterOffsetIfAligned: Int?
    ) {
        self.byteOffset = byteOffset
        self.byteLength = byteLength
        self.splitsCharacter = splitsCharacter
        self.characterOffsetIfAligned = characterOffsetIfAligned
    }
}

public struct CharacterSearchResult: Equatable, Sendable {
    public let matches: [CharacterMatch]
    public let comparisonCount: Int
    public let stoppedByIterationCap: Bool

    public init(
        matches: [CharacterMatch],
        comparisonCount: Int = 0,
        stoppedByIterationCap: Bool = false
    ) {
        self.matches = matches
        self.comparisonCount = comparisonCount
        self.stoppedByIterationCap = stoppedByIterationCap
    }

    public var characterOffsets: [Int] {
        matches.map(\.characterOffset)
    }
}

public struct ByteSearchResult: Equatable, Sendable {
    public let matches: [ByteMatch]
    public let comparisonCount: Int
    public let textByteCount: Int
    public let textCharacterCount: Int

    public init(
        matches: [ByteMatch],
        comparisonCount: Int,
        textByteCount: Int,
        textCharacterCount: Int
    ) {
        self.matches = matches
        self.comparisonCount = comparisonCount
        self.textByteCount = textByteCount
        self.textCharacterCount = textCharacterCount
    }

    public var byteOffsets: [Int] {
        matches.map(\.byteOffset)
    }
}

public enum EmptyPatternPolicy: Sendable {
    /// Use Foundation `range(of:)` as-is. On this toolchain empty pattern yields no match.
    case foundationAsIs
    /// Refuse empty pattern immediately and return an empty result.
    case guardReturnEmpty
    /// Refuse empty pattern by throwing `SubstringSearchError.emptyPattern`.
    case guardThrow
    /// Intentionally unsafe empty-match restart that makes no progress; capped for tests.
    case unguardedInfiniteRisk(iterationCap: Int)
}

public enum SubstringSearchError: Error, Equatable, Sendable {
    case emptyPattern
}

public enum MatchOverlapMode: Sendable {
    case overlapping
    case nonOverlapping
}
