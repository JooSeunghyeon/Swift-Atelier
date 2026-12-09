import Testing
import Foundation
@testable import DifferenceOrder

@Suite("CollectionDifference 적용 순서 테스트")
struct DifferenceOrderTests {
    
    @Test("나열 순서 적용: 첫 번째 사례 성공")
    func testListedOrderFirstCase() {
        let old = ["a","b","c","d"]
        let new = ["a","c","b","e"]
        let diff = new.difference(from: old)
        
        let outcome = applyListedOrder(diff, to: old)
        guard case let .applied(result) = outcome else {
            Issue.record("적용 실패")
            return
        }
        #expect(result == new)
    }
    
    @Test("역순 적용: 첫 번째 사례 실패")
    func testReversedOrderFirstCaseFails() {
        let old = ["a","b","c","d"]
        let new = ["a","c","b","e"]
        let diff = new.difference(from: old)
        
        let outcome = applyReversedOrder(diff, to: old)
        guard case let .applied(result) = outcome else {
            Issue.record("적용 실패")
            return
        }
        #expect(result != new)
        #expect(result == ["a","b","c","d"])
    }
    
    @Test("삽입 먼저 적용: 첫 번째 사례 실패")
    func testInsertionsFirstFirstCaseFails() {
        let old = ["a","b","c","d"]
        let new = ["a","c","b","e"]
        let diff = new.difference(from: old)
        
        let outcome = applyInsertionsFirst(diff, to: old)
        guard case let .applied(result) = outcome else {
            Issue.record("적용 실패")
            return
        }
        #expect(result != new)
    }
    
    @Test("나열 순서 적용: 두 번째 사례 성공")
    func testListedOrderSecondCase() {
        let old = ["a","b","c"]
        let new = ["c","b","a"]
        let diff = new.difference(from: old)
        
        let outcome = applyListedOrder(diff, to: old)
        guard case let .applied(result) = outcome else {
            Issue.record("적용 실패")
            return
        }
        #expect(result == new)
    }
    
    @Test("역순 적용: 두 번째 사례 실패")
    func testReversedOrderSecondCaseFails() {
        let old = ["a","b","c"]
        let new = ["c","b","a"]
        let diff = new.difference(from: old)
        
        let outcome = applyReversedOrder(diff, to: old)
        guard case let .applied(result) = outcome else {
            Issue.record("적용 실패")
            return
        }
        #expect(result != new)
        #expect(result == ["b","a","c"])
    }
    
    @Test("stdlib applying: 올바른 기준")
    func testStdlibApplyingCorrectBase() {
        let old = ["a","b","c","d"]
        let new = ["a","c","b","e"]
        let diff = new.difference(from: old)
        
        let outcome = applyViaStdlib(diff, to: old)
        guard case let .applied(result) = outcome else {
            Issue.record("적용 실패")
            return
        }
        #expect(result == new)
    }
    
    @Test("stdlib applying: 짧은 기준 실패")
    func testStdlibApplyingShortBase() {
        let old = ["a","b","c","d"]
        let new = ["a","c","b","e"]
        let diff = new.difference(from: old)
        let wrongBase = ["a","b"]
        
        let outcome = applyViaStdlib(diff, to: wrongBase)
        guard case .cannotApply = outcome else {
            Issue.record("cannotApply이어야 함")
            return
        }
    }
    
    @Test("stdlib applying: 범위 밖 diff 실패")
    func testStdlibApplyingOutOfRangeDiff() {
        let invalidDiff = CollectionDifference<String>([.remove(offset: 9, element: "z", associatedWith: nil)])
        guard let invalidDiff = invalidDiff else {
            Issue.record("diff 초기화 실패")
            return
        }
        let base = ["a","b","c","d"]
        
        let outcome = applyViaStdlib(invalidDiff, to: base)
        guard case .cannotApply = outcome else {
            Issue.record("cannotApply이어야 함")
            return
        }
    }
    
    @Test("비교 술어: 기본 Equatable은 내용 변경 감지")
    func testPredicateDefaultEquatableDetectsContentChange() {
        struct Row: Equatable {
            let id: Int
            let name: String
        }
        let old = [Row(id: 1, name: "a"), Row(id: 2, name: "b"), Row(id: 3, name: "c")]
        let new = [Row(id: 1, name: "a"), Row(id: 2, name: "B"), Row(id: 3, name: "c")]
        let diff = new.difference(from: old)
        
        #expect(diff.count == 2)
    }
    
    @Test("비교 술어: id 술어는 내용 변경 무시")
    func testPredicateIdPredicateIgnoresContentChange() {
        struct Row: Equatable {
            let id: Int
            let name: String
        }
        let old = [Row(id: 1, name: "a"), Row(id: 2, name: "b"), Row(id: 3, name: "c")]
        let new = [Row(id: 1, name: "a"), Row(id: 2, name: "B"), Row(id: 3, name: "c")]
        let diff = new.difference(from: old, by: { $0.id == $1.id })
        
        #expect(diff.count == 0)
    }
    
    @Test("비교 술어: id 술어 적용은 옛 내용 유지")
    func testPredicateIdPredicateKeepsOldContent() {
        struct Row: Equatable {
            let id: Int
            let name: String
        }
        let old = [Row(id: 1, name: "a"), Row(id: 2, name: "b"), Row(id: 3, name: "c")]
        let new = [Row(id: 1, name: "a"), Row(id: 2, name: "B"), Row(id: 3, name: "c")]
        let diff = new.difference(from: old, by: { $0.id == $1.id })
        
        let outcome = applyViaStdlib(diff, to: old)
        guard case let .applied(result) = outcome else {
            Issue.record("적용 실패")
            return
        }
        #expect(result[1].name == "b")
    }
    
    @Test("내용 갱신 적용: id 술어 이동+내용 갱신")
    func testApplyWithContentUpdate() {
        struct Row: Equatable, Hashable {
            let id: Int
            let name: String
        }
        let old = [Row(id: 1, name: "a"), Row(id: 2, name: "b"), Row(id: 3, name: "c")]
        let new = [Row(id: 2, name: "B"), Row(id: 1, name: "a"), Row(id: 3, name: "c")]
        let diff = new.difference(from: old, by: { $0.id == $1.id }).inferringMoves()
        
        let outcome = applyWithContentUpdate(diff, to: old, newElements: new, identityPredicate: { $0.id == $1.id })
        guard case let .applied(result) = outcome else {
            Issue.record("적용 실패")
            return
        }
        #expect(result == new)
    }
    
    @Test("경계: 빈 old")
    func testEmptyOld() {
        let old: [String] = []
        let new = ["a","b"]
        let diff = new.difference(from: old)
        
        let outcome = applyListedOrder(diff, to: old)
        guard case let .applied(result) = outcome else {
            Issue.record("적용 실패")
            return
        }
        #expect(result == new)
    }
    
    @Test("경계: 빈 new")
    func testEmptyNew() {
        let old = ["a","b","c"]
        let new: [String] = []
        let diff = new.difference(from: old)
        
        let outcome = applyListedOrder(diff, to: old)
        guard case let .applied(result) = outcome else {
            Issue.record("적용 실패")
            return
        }
        #expect(result == new)
    }
    
    @Test("경계: 같은 목록")
    func testSameLists() {
        let old = ["a","b","c"]
        let new = ["a","b","c"]
        let diff = new.difference(from: old)
        
        #expect(diff.count == 0)
        let outcome = applyListedOrder(diff, to: old)
        guard case let .applied(result) = outcome else {
            Issue.record("적용 실패")
            return
        }
        #expect(result == new)
    }
    
    @Test("경계: 중복 원소")
    func testDuplicateElements() {
        let old = ["x","x","y"]
        let new = ["x","y","x","x"]
        let diff = new.difference(from: old)
        
        let outcome = applyListedOrder(diff, to: old)
        guard case let .applied(result) = outcome else {
            Issue.record("적용 실패")
            return
        }
        #expect(result == new)
    }
    
    @Test("경계: 모두 삭제")
    func testAllRemoved() {
        let old = ["a","b","c"]
        let new: [String] = []
        let diff = new.difference(from: old)
        
        let outcome = applyListedOrder(diff, to: old)
        guard case let .applied(result) = outcome else {
            Issue.record("적용 실패")
            return
        }
        #expect(result.isEmpty)
    }
    
    @Test("경계: 모두 삽입")
    func testAllInserted() {
        let old: [String] = []
        let new = ["a","b","c"]
        let diff = new.difference(from: old)
        
        let outcome = applyListedOrder(diff, to: old)
        guard case let .applied(result) = outcome else {
            Issue.record("적용 실패")
            return
        }
        #expect(result == new)
    }
    
    @Test("재정렬 전략: 범위 밖 접근 감지")
    func testRegroupedStrategyDetectsOutOfRange() {
        let old = ["a","b","c"]
        let new = ["c","b","a"]
        let diff = new.difference(from: old)
        
        let outcome = applyRegroupedRemovesAscendingInsertsDescending(diff, to: old)
        switch outcome {
        case .applied(let result):
            #expect(result != new)
        case .indexOutOfRange:
            break
        case .cannotApply:
            Issue.record("예상치 못한 cannotApply")
        }
    }
    
    @Test("세 번째 사례: 나열 순서 성공")
    func testThirdCaseListedOrder() {
        let old = ["1","2","3","4","5"]
        let new = ["5","1","2"]
        let diff = new.difference(from: old)
        
        let outcome = applyListedOrder(diff, to: old)
        guard case let .applied(result) = outcome else {
            Issue.record("적용 실패")
            return
        }
        #expect(result == new)
    }
    
    @Test("단일 원소: 삭제")
    func testSingleElementRemove() {
        let old = ["a"]
        let new: [String] = []
        let diff = new.difference(from: old)
        
        let outcome = applyListedOrder(diff, to: old)
        guard case let .applied(result) = outcome else {
            Issue.record("적용 실패")
            return
        }
        #expect(result.isEmpty)
    }
    
    @Test("단일 원소: 삽입")
    func testSingleElementInsert() {
        let old: [String] = []
        let new = ["a"]
        let diff = new.difference(from: old)
        
        let outcome = applyListedOrder(diff, to: old)
        guard case let .applied(result) = outcome else {
            Issue.record("적용 실패")
            return
        }
        #expect(result == new)
    }
    
    @Test("큰 목록: 나열 순서")
    func testLargeListListedOrder() {
        let old = Array(0..<100).map(String.init)
        let new = Array((0..<100).reversed()).map(String.init)
        let diff = new.difference(from: old)
        
        let outcome = applyListedOrder(diff, to: old)
        guard case let .applied(result) = outcome else {
            Issue.record("적용 실패")
            return
        }
        #expect(result == new)
    }
    
    @Test("stdlib applying: 빈 diff")
    func testStdlibApplyingEmptyDiff() {
        let old = ["a","b","c"]
        let new = ["a","b","c"]
        let diff = new.difference(from: old)
        
        let outcome = applyViaStdlib(diff, to: old)
        guard case let .applied(result) = outcome else {
            Issue.record("적용 실패")
            return
        }
        #expect(result == old)
    }
    
    @Test("내용 갱신: 빈 diff도 내용 갱신")
    func testContentUpdateWithEmptyDiff() {
        struct Row: Equatable, Hashable {
            let id: Int
            let name: String
        }
        let old = [Row(id: 1, name: "a"), Row(id: 2, name: "b")]
        let new = [Row(id: 1, name: "A"), Row(id: 2, name: "B")]
        let diff = new.difference(from: old, by: { $0.id == $1.id })
        
        let outcome = applyWithContentUpdate(diff, to: old, newElements: new, identityPredicate: { $0.id == $1.id })
        guard case let .applied(result) = outcome else {
            Issue.record("적용 실패")
            return
        }
        #expect(result == new)
    }
}
