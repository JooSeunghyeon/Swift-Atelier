import DifferenceOrder
import Foundation

@MainActor
struct CheckRunner {
    var allPassed = true
    
    mutating func verify(_ condition: Bool, _ message: String) {
        if !condition {
            print("✗ \(message)")
            allPassed = false
        } else {
            print("✓ \(message)")
        }
    }
}

@MainActor
func runChecks() {
    print("=== Swift CollectionDifference 적용 순서 및 비교 술어 설계 ===\n")
    
    var checker = CheckRunner()

print("## 전략 A - 나열 순서 (올바른 설계)")
let old1 = ["a","b","c","d"]
let new1 = ["a","c","b","e"]
let diff1 = new1.difference(from: old1)
let outcomeA = applyListedOrder(diff1, to: old1)
if case let .applied(result) = outcomeA {
    checker.verify(result == new1, "전략 A 첫 번째 사례 성공: \(result)")
} else {
    checker.verify(false, "전략 A 첫 번째 사례 실패")
}

    print("\n## 전략 B - 역순 (실패 설계)")
    let outcomeB = applyReversedOrder(diff1, to: old1)
    if case let .applied(result) = outcomeB {
        checker.verify(result != new1, "전략 B 첫 번째 사례 실패 (예상): \(result)")
    } else {
        checker.verify(false, "전략 B 적용 오류")
    }
    
    print("\n## 전략 C - 삽입 먼저 (실패 설계)")
    let outcomeC = applyInsertionsFirst(diff1, to: old1)
    if case let .applied(result) = outcomeC {
        checker.verify(result != new1, "전략 C 첫 번째 사례 실패 (예상): \(result)")
    } else {
        checker.verify(false, "전략 C 적용 오류")
    }
    
    print("\n## 전략 D - 재정렬 (실패 설계)")
    let old2 = ["a","b","c"]
    let new2 = ["c","b","a"]
    let diff2 = new2.difference(from: old2)
    let outcomeD = applyRegroupedRemovesAscendingInsertsDescending(diff2, to: old2)
    switch outcomeD {
    case let .applied(result):
        checker.verify(result != new2, "전략 D 두 번째 사례 실패 (예상): \(result)")
    case .indexOutOfRange(let step, let offset):
        checker.verify(true, "전략 D 범위 밖 접근 (예상): step \(step), offset \(offset)")
    case .cannotApply:
        checker.verify(false, "전략 D 예상치 못한 cannotApply")
    }
    
    print("\n## 전략 E - stdlib applying")
    let outcomeE = applyViaStdlib(diff1, to: old1)
    if case let .applied(result) = outcomeE {
        checker.verify(result == new1, "stdlib applying 성공: \(result)")
    } else {
        checker.verify(false, "stdlib applying 실패")
    }
    
    let wrongBase = ["a","b"]
    let outcomeE2 = applyViaStdlib(diff1, to: wrongBase)
    if case .cannotApply = outcomeE2 {
        checker.verify(true, "stdlib applying 짧은 기준 cannotApply (예상)")
    } else {
        checker.verify(false, "stdlib applying 짧은 기준 오류")
    }
    
    print("\n## 비교 술어: 기본 Equatable vs id 술어")
    struct Row: Equatable, Hashable {
        let id: Int
        let name: String
    }
    
    let oldRows = [Row(id: 1, name: "a"), Row(id: 2, name: "b"), Row(id: 3, name: "c")]
    let newRowsSame = [Row(id: 1, name: "a"), Row(id: 2, name: "B"), Row(id: 3, name: "c")]
    let diffDefault = newRowsSame.difference(from: oldRows)
    checker.verify(diffDefault.count == 2, "기본 Equatable: 내용 변경 감지 (diff count \(diffDefault.count))")
    
    let diffById = newRowsSame.difference(from: oldRows, by: { $0.id == $1.id })
    checker.verify(diffById.count == 0, "id 술어: 내용 변경 무시 (diff count \(diffById.count))")
    
    let appliedById = applyViaStdlib(diffById, to: oldRows)
    if case let .applied(result) = appliedById {
        checker.verify(result[1].name == "b", "id 술어 적용: 옛 내용 유지 (\(result[1].name))")
    } else {
        checker.verify(false, "id 술어 적용 실패")
    }
    
    print("\n## 보정 F - 이동+내용 갱신")
    let newRowsMove = [Row(id: 2, name: "B"), Row(id: 1, name: "a"), Row(id: 3, name: "c")]
    let diffByIdMove = newRowsMove.difference(from: oldRows, by: { $0.id == $1.id }).inferringMoves()
    let outcomeF = applyWithContentUpdate(diffByIdMove, to: oldRows, newElements: newRowsMove, identityPredicate: { $0.id == $1.id })
    if case let .applied(result) = outcomeF {
        checker.verify(result == newRowsMove, "보정 F 이동+내용 갱신 성공: \(result)")
    } else {
        checker.verify(false, "보정 F 실패")
    }
    
    print("\n## 경계 케이스")
    let emptyOld: [String] = []
    let emptyNew = ["a","b"]
    let diffEmpty1 = emptyNew.difference(from: emptyOld)
    let outcomeEmpty1 = applyListedOrder(diffEmpty1, to: emptyOld)
    if case let .applied(result) = outcomeEmpty1 {
        checker.verify(result == emptyNew, "빈 old 삽입: \(result)")
    } else {
        checker.verify(false, "빈 old 삽입 실패")
    }
    
    let fullOld = ["a","b","c"]
    let emptyResult: [String] = []
    let diffEmpty2 = emptyResult.difference(from: fullOld)
    let outcomeEmpty2 = applyListedOrder(diffEmpty2, to: fullOld)
    if case let .applied(result) = outcomeEmpty2 {
        checker.verify(result.isEmpty, "빈 new 삭제: 개수 \(result.count)")
    } else {
        checker.verify(false, "빈 new 삭제 실패")
    }
    
    let sameDiff = old1.difference(from: old1)
    checker.verify(sameDiff.count == 0, "같은 목록 빈 diff")
    
    let duplicateOld = ["x","x","y"]
    let duplicateNew = ["x","y","x","x"]
    let diffDup = duplicateNew.difference(from: duplicateOld)
    let outcomeDup = applyListedOrder(diffDup, to: duplicateOld)
    if case let .applied(result) = outcomeDup {
        checker.verify(result == duplicateNew, "중복 원소 성공: \(result)")
    } else {
        checker.verify(false, "중복 원소 실패")
    }
    
    print("")
    if checker.allPassed {
        print("ALL_CHECKS_PASSED")
    } else {
        print("SOME_CHECKS_FAILED")
        exit(1)
    }
}

await runChecks()
