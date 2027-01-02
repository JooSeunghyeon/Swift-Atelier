import Testing
@testable import SubstringSearchDesign

@Suite("Substring search overlap / UTF-8 boundary / KMP 설계 테스트")
struct SubstringSearchDesignTests {

    // MARK: - A: NaiveRestartSearch failures

    @Test("Naive: aaaa/aa는 겹침을 놓치고 [0,2]만 반환한다")
    func testNaiveMissesOverlapAAAA() throws {
        let actual = try NaiveRestartSearch.findAll(in: "aaaa", pattern: "aa")
        #expect(actual.characterOffsets == [0, 2])
        #expect(actual.matches.count == 2)
    }

    @Test("Naive: abababa/aba는 겹침을 놓치고 [0,4]만 반환한다")
    func testNaiveMissesOverlapABABABA() throws {
        let actual = try NaiveRestartSearch.findAll(in: "abababa", pattern: "aba")
        #expect(actual.characterOffsets == [0, 4])
        #expect(actual.matches.count == 2)
    }

    @Test("Naive: Foundation 빈 패턴은 매치 0건이다")
    func testNaiveFoundationEmptyPatternReturnsZero() {
        let actual = NaiveRestartSearch.findAllAllowingEmptyAsFoundation(in: "abc", pattern: "")
        #expect(actual.matches.isEmpty)
        #expect(actual.stoppedByIterationCap == false)
    }

    @Test("Naive: guardReturnEmpty는 빈 패턴에서 []")
    func testNaiveGuardReturnEmpty() throws {
        let actual = try NaiveRestartSearch.findAll(
            in: "abc",
            pattern: "",
            emptyPatternPolicy: .guardReturnEmpty
        )
        #expect(actual.matches.isEmpty)
    }

    @Test("Naive: guardThrow는 emptyPattern을 throw한다")
    func testNaiveGuardThrow() {
        #expect(throws: SubstringSearchError.emptyPattern) {
            _ = try NaiveRestartSearch.findAll(
                in: "abc",
                pattern: "",
                emptyPatternPolicy: .guardThrow
            )
        }
    }

    @Test("Naive: unguarded 빈 패턴은 cap까지 증가하고 종료한다")
    func testNaiveUnguardedEmptyHitsCap() throws {
        let actual = try NaiveRestartSearch.findAll(
            in: "abc",
            pattern: "",
            emptyPatternPolicy: .unguardedInfiniteRisk(iterationCap: 5)
        )
        #expect(actual.stoppedByIterationCap)
        #expect(actual.matches.count == 5)
        #expect(actual.characterOffsets == [0, 0, 0, 0, 0])
    }

    @Test("Naive: 매치 없음 / 시작·끝 매치 / 동일 문자열")
    func testNaiveBoundaries() throws {
        let none = try NaiveRestartSearch.findAll(in: "abcdef", pattern: "zz")
        #expect(none.matches.isEmpty)
        let start = try NaiveRestartSearch.findAll(in: "abc", pattern: "ab")
        #expect(start.characterOffsets == [0])
        let end = try NaiveRestartSearch.findAll(in: "abc", pattern: "bc")
        #expect(end.characterOffsets == [1])
        let identical = try NaiveRestartSearch.findAll(in: "swift", pattern: "swift")
        #expect(identical.characterOffsets == [0])
        let longer = try NaiveRestartSearch.findAll(in: "ab", pattern: "abcd")
        #expect(longer.matches.isEmpty)
        let emptyText = try NaiveRestartSearch.findAll(in: "", pattern: "a")
        #expect(emptyText.matches.isEmpty)
        let single = try NaiveRestartSearch.findAll(in: "a", pattern: "a")
        #expect(single.characterOffsets == [0])
    }

    // MARK: - B: ByteLevelSearch failures

    @Test("ByteLevel: decomposed café에서 'e'는 바이트 3에서 grapheme을 쪼갠다")
    func testByteLevelSplitsDecomposedE() {
        let actual = ByteLevelSearch.findAll(in: Scenarios.decomposedCafe, pattern: "e")
        #expect(actual.byteOffsets == [3])
        #expect(actual.matches.count == 1)
        #expect(actual.matches[0].splitsCharacter)
        #expect(actual.matches[0].byteLength == 1)
        #expect(actual.textCharacterCount == 4)
        #expect(actual.textByteCount == 6)
        #expect(actual.matches[0].characterOffsetIfAligned == nil)
        #expect(actual.textByteCount != actual.textCharacterCount)
    }

    @Test("ByteLevel: combining acute는 Character 내부 바이트에서 매치한다")
    func testByteLevelSplitsCombiningAcute() {
        let actual = ByteLevelSearch.findAll(in: Scenarios.decomposedCafe, pattern: "\u{301}")
        #expect(actual.byteOffsets == [4])
        #expect(actual.matches[0].splitsCharacter)
    }

    @Test("ByteLevel: ZWJ 가족 이모지에서 man 이모지 매치는 단일 Character를 쪼갠다")
    func testByteLevelSplitsZWJFamily() {
        let actual = ByteLevelSearch.findAll(in: Scenarios.familyZWJ, pattern: Scenarios.manEmoji)
        #expect(actual.matches.count == 1)
        #expect(actual.textCharacterCount == 1)
        #expect(actual.matches[0].byteOffset == 0)
        #expect(actual.matches[0].splitsCharacter)
        #expect(actual.textByteCount > actual.matches[0].byteLength)
    }

    @Test("ByteLevel: 국기 이모지에서 regional indicator 매치는 Character를 쪼갠다")
    func testByteLevelSplitsFlag() {
        let actual = ByteLevelSearch.findAll(in: Scenarios.flagKR, pattern: Scenarios.regionalIndicatorK)
        #expect(actual.matches.count == 1)
        #expect(actual.textCharacterCount == 1)
        #expect(actual.matches[0].splitsCharacter)
    }

    @Test("ByteLevel: precomposed café에서 'e' 바이트는 없다")
    func testByteLevelNoEInPrecomposed() {
        let actual = ByteLevelSearch.findAll(in: Scenarios.precomposedCafe, pattern: "e")
        #expect(actual.matches.isEmpty)
        #expect(actual.textByteCount == 5)
    }

    @Test("ByteLevel: Hangul jamo UTF-8은 syllable UTF-8과 달라 바이트 검색이 실패한다")
    func testByteLevelHangulEncodingMismatch() {
        #expect(Scenarios.hangulSyllable == Scenarios.hangulJamo)
        let actual = ByteLevelSearch.findAll(
            in: Scenarios.hangulSyllable + "글",
            pattern: Scenarios.hangulJamo
        )
        #expect(actual.matches.isEmpty)
    }

    @Test("ByteLevel: 최악 입력에서 비교 횟수가 이차에 가깝게 커진다")
    func testByteLevelQuadraticGrowth() {
        let small = ByteLevelSearch.measureQuadraticWorstCase(textACount: 100, patternACount: 25)
        let large = ByteLevelSearch.measureQuadraticWorstCase(textACount: 400, patternACount: 100)
        // text=a^n+b, pattern=a^m+b → 거의 모든 시작점에서 m개의 a 일치 후 b 불일치.
        #expect(small.comparisonCount == 1_976)
        #expect(large.comparisonCount == 30_401)
        #expect(large.comparisonCount > small.comparisonCount * 10)
        #expect(large.matches.count == 1)
        #expect(small.matches.count == 1)
    }

    @Test("ByteLevel: 빈 텍스트·패턴 길이 초과·단일 바이트")
    func testByteLevelBoundaries() {
        #expect(ByteLevelSearch.findAll(in: "", pattern: "a").matches.isEmpty)
        #expect(ByteLevelSearch.findAll(in: "ab", pattern: "abcd").matches.isEmpty)
        let single = ByteLevelSearch.findAll(in: "z", pattern: "z")
        #expect(single.byteOffsets == [0])
        #expect(single.matches[0].splitsCharacter == false)
        #expect(ByteLevelSearch.findAll(in: "abc", pattern: "").matches.isEmpty)
    }

    // MARK: - C: KMPCharacterSearch guarantees

    @Test("KMP: aaaa/aa overlapping은 [0,1,2]")
    func testKMPOverlapAAAA() throws {
        let actual = try KMPCharacterSearch.findAll(in: "aaaa", pattern: "aa")
        #expect(actual.characterOffsets == [0, 1, 2])
    }

    @Test("KMP: abababa/aba overlapping은 [0,2,4]")
    func testKMPOverlapABABABA() throws {
        let actual = try KMPCharacterSearch.findAll(in: "abababa", pattern: "aba")
        #expect(actual.characterOffsets == [0, 2, 4])
    }

    @Test("KMP: non-overlapping 모드는 Naive ASCII 카운트와 같다")
    func testKMPNonOverlappingMatchesNaive() throws {
        let naive = try NaiveRestartSearch.findAll(in: "aaaa", pattern: "aa")
        let kmp = try KMPCharacterSearch.findAll(in: "aaaa", pattern: "aa", mode: .nonOverlapping)
        #expect(kmp.characterOffsets == naive.characterOffsets)
        let naiveABA = try NaiveRestartSearch.findAll(in: "abababa", pattern: "aba")
        let kmpABA = try KMPCharacterSearch.findAll(
            in: "abababa",
            pattern: "aba",
            mode: .nonOverlapping
        )
        #expect(kmpABA.characterOffsets == naiveABA.characterOffsets)
    }

    @Test("KMP: failure table ababaca == [0,0,1,2,3,0,1]")
    func testKMPFailureTable() {
        let actual = KMPCharacterSearch.buildFailureTable(for: "ababaca")
        #expect(actual == [0, 0, 1, 2, 3, 0, 1])
        #expect(KMPCharacterSearch.buildFailureTable(for: "") == [])
        #expect(KMPCharacterSearch.buildFailureTable(for: "a") == [0])
    }

    @Test("KMP: 빈 패턴은 emptyPattern throw")
    func testKMPEmptyPatternThrows() {
        #expect(throws: SubstringSearchError.emptyPattern) {
            _ = try KMPCharacterSearch.findAll(in: "abc", pattern: "")
        }
    }

    @Test("KMP: 빈 텍스트·패턴 더 김·동일·단일 문자·무매치·양끝")
    func testKMPBoundaries() throws {
        #expect(try KMPCharacterSearch.findAll(in: "", pattern: "a").matches.isEmpty)
        #expect(try KMPCharacterSearch.findAll(in: "ab", pattern: "abcd").matches.isEmpty)
        #expect(try KMPCharacterSearch.findAll(in: "swift", pattern: "swift").characterOffsets == [0])
        #expect(try KMPCharacterSearch.findAll(in: "a", pattern: "a").characterOffsets == [0])
        #expect(try KMPCharacterSearch.findAll(in: "abc", pattern: "z").matches.isEmpty)
        #expect(try KMPCharacterSearch.findAll(in: "abc", pattern: "ab").characterOffsets == [0])
        #expect(try KMPCharacterSearch.findAll(in: "abc", pattern: "bc").characterOffsets == [1])
        #expect(try KMPCharacterSearch.findAll(in: "aaa", pattern: "a").characterOffsets == [0, 1, 2])
    }

    @Test("KMP: grapheme/emoji/flag/Hangul Character 경계를 지키며 정규 등가를 존중한다")
    func testKMPUnicodeGuarantees() throws {
        #expect(try KMPCharacterSearch.findAll(in: Scenarios.decomposedCafe, pattern: "e").matches.isEmpty)
        #expect(
            try KMPCharacterSearch.findAll(in: Scenarios.decomposedCafe, pattern: "\u{00E9}")
                .characterOffsets == [3]
        )
        #expect(
            try KMPCharacterSearch.findAll(in: Scenarios.precomposedCafe, pattern: "e\u{301}")
                .characterOffsets == [3]
        )
        #expect(Character("\u{00E9}") == Character("e\u{301}"))
        #expect(try KMPCharacterSearch.findAll(in: Scenarios.familyZWJ, pattern: Scenarios.manEmoji).matches.isEmpty)
        #expect(
            try KMPCharacterSearch.findAll(in: Scenarios.familyZWJ, pattern: Scenarios.familyZWJ)
                .characterOffsets == [0]
        )
        #expect(try KMPCharacterSearch.findAll(in: Scenarios.flagKR, pattern: Scenarios.regionalIndicatorK).matches.isEmpty)
        #expect(
            try KMPCharacterSearch.findAll(
                in: Scenarios.hangulSyllable + "글",
                pattern: Scenarios.hangulJamo
            ).characterOffsets == [0]
        )
    }

    @Test("KMP: 최악 입력 비교 횟수는 2n 이하다")
    func testKMPComparisonBound() throws {
        let text = Scenarios.makeWorstCaseText(aCount: 5_000)
        let pattern = Scenarios.makeWorstCasePattern(aCount: 128)
        let actual = try KMPCharacterSearch.findAll(in: text, pattern: pattern)
        #expect(actual.comparisonCount <= 2 * text.count)
        #expect(actual.matches.count == 1)
    }

    @Test("KMP: 시드 RNG brute-force Character 교차검증")
    func testKMPRandomizedCrossCheck() throws {
        #expect(
            try Scenarios.crossCheckKMPAgainstBruteForce(
                textLength: 64,
                patternLength: 3,
                trials: 80,
                seed: 2_027_010_2
            )
        )
        #expect(
            try Scenarios.crossCheckKMPAgainstBruteForce(
                textLength: 32,
                patternLength: 1,
                trials: 40,
                seed: 99
            )
        )
    }

    @Test("정규 등가: precomposed/decomposed 문자열·Character 동등")
    func testCanonicalEquivalenceFacts() {
        #expect(Scenarios.decomposedCafe == Scenarios.precomposedCafe)
        #expect(Character("\u{00E9}") == Character("e\u{301}"))
        #expect(Scenarios.hangulSyllable == Scenarios.hangulJamo)
        #expect(Scenarios.decomposedCafe.count == 4)
        #expect(Array(Scenarios.decomposedCafe.utf8).count == 6)
        #expect(Array(Scenarios.precomposedCafe.utf8).count == 5)
    }
}
