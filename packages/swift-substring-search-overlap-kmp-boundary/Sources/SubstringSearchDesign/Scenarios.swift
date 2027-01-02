/// Deterministic fixtures and helpers shared by Demo, Bench, and Tests.
public enum Scenarios {
    public static let overlapTextAAAA = "aaaa"
    public static let overlapPatternAA = "aa"
    public static let overlapTextABABABA = "abababa"
    public static let overlapPatternABA = "aba"
    public static let failurePatternABABACA = "ababaca"
    public static let expectedFailureTableABABACA: [Int] = [0, 0, 1, 2, 3, 0, 1]

    public static let decomposedCafe = "cafe\u{301}"
    public static let precomposedCafe = "caf\u{00E9}"
    public static let combiningAcute = "\u{301}"
    public static let familyZWJ = "👨\u{200D}👩\u{200D}👧"
    public static let manEmoji = "👨"
    public static let flagKR = "🇰🇷"
    public static let regionalIndicatorK = "🇰"
    public static let hangulSyllable = "한"
    public static let hangulJamo = "\u{1112}\u{1161}\u{11AB}"

    public static func naiveOverlapAAAA() throws -> CharacterSearchResult {
        try NaiveRestartSearch.findAll(in: overlapTextAAAA, pattern: overlapPatternAA)
    }

    public static func kmpOverlapAAAA() throws -> CharacterSearchResult {
        try KMPCharacterSearch.findAll(in: overlapTextAAAA, pattern: overlapPatternAA)
    }

    public static func naiveOverlapABABABA() throws -> CharacterSearchResult {
        try NaiveRestartSearch.findAll(in: overlapTextABABABA, pattern: overlapPatternABA)
    }

    public static func kmpOverlapABABABA() throws -> CharacterSearchResult {
        try KMPCharacterSearch.findAll(in: overlapTextABABABA, pattern: overlapPatternABA)
    }

    public static func kmpNonOverlapAAAA() throws -> CharacterSearchResult {
        try KMPCharacterSearch.findAll(
            in: overlapTextAAAA,
            pattern: overlapPatternAA,
            mode: .nonOverlapping
        )
    }

    public static func byteSearchEInDecomposedCafe() -> ByteSearchResult {
        ByteLevelSearch.findAll(in: decomposedCafe, pattern: "e")
    }

    public static func byteSearchAcuteInDecomposedCafe() -> ByteSearchResult {
        ByteLevelSearch.findAll(in: decomposedCafe, pattern: combiningAcute)
    }

    public static func byteSearchManInFamily() -> ByteSearchResult {
        ByteLevelSearch.findAll(in: familyZWJ, pattern: manEmoji)
    }

    public static func byteSearchRegionalInFlag() -> ByteSearchResult {
        ByteLevelSearch.findAll(in: flagKR, pattern: regionalIndicatorK)
    }

    public static func makeRandomASCIIText(length: Int, seed: UInt64) -> String {
        var rng = SeededRNG(seed: seed)
        let alphabet: [Character] = Array("abcdefghijklmnopqrstuvwxyz")
        var characters: [Character] = []
        characters.reserveCapacity(length)
        var index = 0
        while index < length {
            characters.append(alphabet[rng.nextInt(upperBound: alphabet.count)])
            index += 1
        }
        return String(characters)
    }

    public static func makeWorstCaseText(aCount: Int) -> String {
        String(repeating: "a", count: aCount) + "b"
    }

    public static func makeWorstCasePattern(aCount: Int) -> String {
        String(repeating: "a", count: aCount) + "b"
    }

    public static func crossCheckKMPAgainstBruteForce(
        textLength: Int,
        patternLength: Int,
        trials: Int,
        seed: UInt64
    ) throws -> Bool {
        var rng = SeededRNG(seed: seed)
        var trial = 0
        while trial < trials {
            let text = makeRandomASCIIText(length: textLength, seed: rng.next())
            let pattern = makeRandomASCIIText(length: patternLength, seed: rng.next())
            let kmp = try KMPCharacterSearch.findAll(in: text, pattern: pattern)
            let brute = try BruteForceCharacterSearch.findAllOverlapping(in: text, pattern: pattern)
            if kmp.characterOffsets != brute.characterOffsets {
                return false
            }
            trial += 1
        }
        return true
    }
}
