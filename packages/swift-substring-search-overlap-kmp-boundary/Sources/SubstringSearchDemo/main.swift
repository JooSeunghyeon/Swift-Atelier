import Foundation
import SubstringSearchDesign

struct CheckRunner {
    var allPassed: Bool = true

    mutating func verify(_ condition: Bool, _ message: String) {
        if condition {
            print("PASS: \(message)")
        } else {
            print("FAIL: \(message)")
            allPassed = false
        }
    }
}

@main
struct SubstringSearchDemo {
    static func main() {
        print("=== Swift substring search: naive restart / UTF-8 / KMP Character ===\n")
        var checker = CheckRunner()

        print("## 1. Overlap miss — NaiveRestart vs KMP")
        do {
            let naiveAAAA = try NaiveRestartSearch.findAll(in: "aaaa", pattern: "aa")
            let kmpAAAA = try KMPCharacterSearch.findAll(in: "aaaa", pattern: "aa")
            let kmpAAAANon = try KMPCharacterSearch.findAll(
                in: "aaaa",
                pattern: "aa",
                mode: .nonOverlapping
            )
            print("aaaa/aa Naive offsets=\(naiveAAAA.characterOffsets) count=\(naiveAAAA.matches.count)")
            print("aaaa/aa KMP overlapping offsets=\(kmpAAAA.characterOffsets) count=\(kmpAAAA.matches.count)")
            print("aaaa/aa KMP non-overlapping offsets=\(kmpAAAANon.characterOffsets) count=\(kmpAAAANon.matches.count)")
            checker.verify(
                naiveAAAA.characterOffsets == [0, 2] && naiveAAAA.matches.count == 2,
                "Naive aaaa/aa -> [0,2] (겹침 누락)"
            )
            checker.verify(
                kmpAAAA.characterOffsets == [0, 1, 2] && kmpAAAA.matches.count == 3,
                "KMP overlapping aaaa/aa -> [0,1,2]"
            )
            checker.verify(
                kmpAAAANon.characterOffsets == naiveAAAA.characterOffsets,
                "KMP non-overlapping matches Naive on ASCII aaaa/aa"
            )

            let naiveABA = try NaiveRestartSearch.findAll(in: "abababa", pattern: "aba")
            let kmpABA = try KMPCharacterSearch.findAll(in: "abababa", pattern: "aba")
            print("abababa/aba Naive offsets=\(naiveABA.characterOffsets) count=\(naiveABA.matches.count)")
            print("abababa/aba KMP offsets=\(kmpABA.characterOffsets) count=\(kmpABA.matches.count)")
            checker.verify(
                naiveABA.characterOffsets == [0, 4] && naiveABA.matches.count == 2,
                "Naive abababa/aba -> [0,4]"
            )
            checker.verify(
                kmpABA.characterOffsets == [0, 2, 4] && kmpABA.matches.count == 3,
                "KMP abababa/aba -> [0,2,4]"
            )
        } catch {
            print("FAIL: overlap section threw \(error)")
            checker.allPassed = false
        }

        print("\n## 2. Empty pattern policy")
        let foundationEmpty = NaiveRestartSearch.findAllAllowingEmptyAsFoundation(in: "abc", pattern: "")
        print("Foundation range(of:\"\") via Naive policy count=\(foundationEmpty.matches.count)")
        checker.verify(foundationEmpty.matches.isEmpty, "Foundation empty pattern -> 0 matches")
        do {
            _ = try NaiveRestartSearch.findAll(in: "abc", pattern: "", emptyPatternPolicy: .guardThrow)
            checker.verify(false, "guardThrow should throw")
        } catch SubstringSearchError.emptyPattern {
            checker.verify(true, "Naive guardThrow throws emptyPattern")
        } catch {
            checker.verify(false, "unexpected error \(error)")
        }
        let unguarded = try! NaiveRestartSearch.findAll(
            in: "abc",
            pattern: "",
            emptyPatternPolicy: .unguardedInfiniteRisk(iterationCap: 8)
        )
        print("unguarded empty risk matches=\(unguarded.matches.count) stoppedByCap=\(unguarded.stoppedByIterationCap)")
        checker.verify(
            unguarded.stoppedByIterationCap && unguarded.matches.count == 8,
            "unguarded empty pattern hits iteration cap (8)"
        )
        do {
            _ = try KMPCharacterSearch.findAll(in: "abc", pattern: "")
            checker.verify(false, "KMP empty should throw")
        } catch SubstringSearchError.emptyPattern {
            checker.verify(true, "KMP empty pattern throws emptyPattern")
        } catch {
            checker.verify(false, "unexpected KMP error \(error)")
        }

        print("\n## 3. Unicode boundary — ByteLevel splits Character")
        let decomposed = Scenarios.decomposedCafe
        let precomposed = Scenarios.precomposedCafe
        print("decomposed=\(decomposed) chars=\(decomposed.count) utf8=\(Array(decomposed.utf8))")
        print("precomposed=\(precomposed) chars=\(precomposed.count) utf8=\(Array(precomposed.utf8))")
        print("Character é equal decomposed? \(Character("\u{00E9}") == Character("e\u{301}"))")
        print("String equal? \(decomposed == precomposed)")
        let byteE = ByteLevelSearch.findAll(in: decomposed, pattern: "e")
        print("ByteLevel 'e' in decomposed offsets=\(byteE.byteOffsets) splits=\(byteE.matches.map(\.splitsCharacter))")
        checker.verify(
            byteE.byteOffsets == [3] && byteE.matches[0].splitsCharacter == true,
            "ByteLevel finds 'e' at byte 3 and splits grapheme"
        )
        do {
            let kmpE = try KMPCharacterSearch.findAll(in: decomposed, pattern: "e")
            print("KMP 'e' in decomposed offsets=\(kmpE.characterOffsets)")
            checker.verify(kmpE.matches.isEmpty, "KMP Character search does not split é")
            let kmpAccent = try KMPCharacterSearch.findAll(in: decomposed, pattern: "\u{00E9}")
            print("KMP precomposed é in decomposed offsets=\(kmpAccent.characterOffsets)")
            checker.verify(
                kmpAccent.characterOffsets == [3],
                "KMP finds canonically equivalent é at character offset 3"
            )
        } catch {
            print("FAIL: unicode KMP threw \(error)")
            checker.allPassed = false
        }
        let byteAcute = ByteLevelSearch.findAll(in: decomposed, pattern: "\u{301}")
        print("ByteLevel combining acute offsets=\(byteAcute.byteOffsets) splits=\(byteAcute.matches.map(\.splitsCharacter))")
        checker.verify(
            byteAcute.byteOffsets == [4] && byteAcute.matches[0].splitsCharacter == true,
            "ByteLevel combining acute splits Character at byte 4"
        )
        let family = ByteLevelSearch.findAll(in: Scenarios.familyZWJ, pattern: Scenarios.manEmoji)
        print("ByteLevel man in ZWJ family offsets=\(family.byteOffsets) splits=\(family.matches.map(\.splitsCharacter)) textChars=\(family.textCharacterCount) textBytes=\(family.textByteCount)")
        checker.verify(
            family.matches.count == 1 && family.matches[0].splitsCharacter && family.textCharacterCount == 1,
            "ZWJ family: byte match splits the single Character"
        )

        print("\n## 4. Failure table + linear vs quadratic comparisons")
        let table = KMPCharacterSearch.buildFailureTable(for: Scenarios.failurePatternABABACA)
        print("failure(ababaca)=\(table)")
        checker.verify(table == Scenarios.expectedFailureTableABABACA, "failure table ababaca == [0,0,1,2,3,0,1]")
        let worstByte = ByteLevelSearch.measureQuadraticWorstCase(textACount: 200, patternACount: 50)
        print("ByteLevel worst textA=200 patternA=50 comparisons=\(worstByte.comparisonCount)")
        checker.verify(
            worstByte.comparisonCount > 200 * 20,
            "ByteLevel worst-case comparisons grow toward O(n·m)"
        )
        do {
            let text = Scenarios.makeWorstCaseText(aCount: 2_000)
            let pattern = Scenarios.makeWorstCasePattern(aCount: 50)
            let kmp = try KMPCharacterSearch.findAll(in: text, pattern: pattern)
            print("KMP worst n=2001 m=51 comparisons=\(kmp.comparisonCount) bound=\(2 * text.count)")
            checker.verify(
                kmp.comparisonCount <= 2 * text.count,
                "KMP comparisons <= 2n on worst-case input"
            )
            checker.verify(kmp.matches.count == 1, "KMP finds the single terminal match")
        } catch {
            print("FAIL: linear section threw \(error)")
            checker.allPassed = false
        }

        print("\n## 5. Hangul syllable vs jamo canonical equivalence")
        print("syllable==jamo? \(Scenarios.hangulSyllable == Scenarios.hangulJamo)")
        let byteHangul = ByteLevelSearch.findAll(
            in: Scenarios.hangulSyllable + "글",
            pattern: Scenarios.hangulJamo
        )
        print("ByteLevel jamo pattern in syllable text matches=\(byteHangul.matches.count)")
        do {
            let kmpHangul = try KMPCharacterSearch.findAll(
                in: Scenarios.hangulSyllable + "글",
                pattern: Scenarios.hangulJamo
            )
            print("KMP jamo pattern in syllable text offsets=\(kmpHangul.characterOffsets)")
            checker.verify(byteHangul.matches.isEmpty, "ByteLevel misses different UTF-8 for same Character")
            checker.verify(kmpHangul.characterOffsets == [0], "KMP matches via Character equality")
        } catch {
            print("FAIL: hangul section threw \(error)")
            checker.allPassed = false
        }

        print("")
        if checker.allPassed {
            print("ALL_CHECKS_PASSED")
        } else {
            print("SOME_CHECKS_FAILED")
        }
    }
}
