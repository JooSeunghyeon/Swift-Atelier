# Swift Atelier

문법을 확인하려고 짜 본 코드다. 왜 적었는지는 각 폴더 README에 둔다.

## 목록

- [swift-optional-chaining-lookup](packages/swift-optional-chaining-lookup/README.md): 옵셔널 체이닝으로 중첩된 딕셔너리 값을 안전하게 꺼내는 예제
- [swift-generic-equatable-where-error](packages/swift-generic-equatable-where-error/README.md): Equatable where 절이 걸린 제네릭 함수에 제약을 만족하지 않는 타입을 넘겼을 때 나오는 컴파일 에러 메시지를 직접 확인한다.
- [swift-mutating-protocol-class-conformance-error](packages/swift-mutating-protocol-class-conformance-error/README.md): mutating 요구사항 프로토콜을 class가 채택할 때 mutating 키워드가 무시되는지, 컴파일 에러로 나오는지 확인한다.
- [swift-force-unwrap-nil-crash-location](packages/swift-force-unwrap-nil-crash-location/README.md): Swift 옵셔널 강제 해제(!)에서 nil을 만났을 때 나오는 Fatal error 메시지의 파일명과 줄 번호를 직접 확인한다.
- [swift-lazy-sequence-repeated-evaluation-count](packages/swift-lazy-sequence-repeated-evaluation-count/README.md): Swift lazy 시퀀스/컬렉션에서 변환 클로저가 언제, 몇 번 호출되는지를 호출 횟수 카운터로 측정해 eager map과 비교한다.
- [swift-async-let-sibling-cancellation-on-throw](packages/swift-async-let-sibling-cancellation-on-throw/README.md): async let 형제 태스크 중 하나가 실패할 때 await 순서가 에러 관찰 시점을 결정하고, 미대기 자식이 암묵적으로 취소되는 동작을 확인한다.
- [swift-task-local-context-propagation](packages/swift-task-local-context-propagation/README.md): Swift TaskLocal 값이 자식·Task{}에는 전파되고 Task.detached·저장된 콜백에서는 끊기는 지점과 명시 캡처 설계를 비교하는 예제
- [swift-enum-raw-value-persistence](packages/swift-enum-raw-value-persistence/README.md): Swift enum rawValue 영속성 호환 테스트: 저장된 Int rawValue가 있는 상태에서 enum에 case를 중간에 끼워 넣을 때 암묵적 Int rawValue는 뒤 case들의 값이 밀려 옛 데이터가 조용히 다른 case로 해석되는 지점과, 명시 Int rawValue·String rawValue·unknown 보존 래퍼 설계를 비교하는 예제
- [swift-array-slice-index-rebase-retention](packages/swift-array-slice-index-rebase-retention/README.md): ArraySlice가 원본 배열과 인덱스·버퍼를 공유하여 0 기반 접근 시 잘못된 원소를 읽고, 작은 슬라이스가 큰 버퍼 전체를 유지하는 문제를 관찰하고, startIndex 기반 접근과 Array(slice) 재기반 설계를 비교하는 예제
- [swift-task-group-fanout-concurrency-limit](packages/swift-task-group-fanout-concurrency-limit/README.md): TaskGroup에서 항목을 동시 처리할 때 무제한 fan-out과 완료 순서 의존의 문제를 확인하고, 청크 배치와 슬라이딩 윈도 + 인덱스 태그 설계로 한도와 순서를 함께 지키는 패턴을 비교하는 예제
- [swift-collection-difference-application-order](packages/swift-collection-difference-application-order/README.md): CollectionDifference 적용 순서와 비교 술어 설계: 나열 순서 적용만 올바르고 역순·재정렬은 실패하며, id 술어는 내용 변경을 무시하므로 적용 후 내용 갱신이 필요한 지점을 확인하는 예제
- [swift-mutex-compound-operation-atomicity](packages/swift-mutex-compound-operation-atomicity/README.md): Synchronization.Mutex로 잔액 같은 공유 상태를 보호할 때 읽기·쓰기 분리로 갱신이 유실되는 지점과, 한 번의 withLock 판단+갱신·트랜잭션 롤백·중첩 잠금 설계를 비교하는 예제
- [swift-linked-list-recursive-deinit-teardown](packages/swift-linked-list-recursive-deinit-teardown/README.md): 연결 리스트 deinit에서 next를 직접 놓을 때 중첩 해제로 스택이 넘치는 지점과, deinit 없음·next 미접촉·유일성 검사 반복 해제·공유 꼬리·배열 아레나를 비교하는 예제
- [swift-binary-buffer-unaligned-load-endian-parsing](packages/swift-binary-buffer-unaligned-load-endian-parsing/README.md): UnsafeRawBufferPointer 비정렬 load 트랩·loadUnaligned·네트워크 엔디안·Data 슬라이스 startIndex 버그와 경계 검사 BinaryFrameReader 설계를 비교하는 예제
- [swift-atomic-file-write-crash-consistency](packages/swift-atomic-file-write-crash-consistency/README.md): Swift 파일 원자적 저장·충돌/부분 쓰기 일관성: in-place truncate·remove-then-move·고정 .tmp 실패 모드와 rename 기반 AtomicFileStore(symlink/fsync/권한·orphan 0)를 비교하는 예제
- [swift-lru-cache-eviction-recency-design](packages/swift-lru-cache-eviction-recency-design/README.md): Swift LRU 캐시 eviction·recency 설계: get 미갱신·order 중복 NaiveArray와 O(n) FixedArray, O(1) 이중 연결 LinkedList(누수·반복 teardown·capacity 정책)를 비교하는 예제
- [swift-substring-search-overlap-kmp-boundary](packages/swift-substring-search-overlap-kmp-boundary/README.md): Swift substring 검색 설계: NaiveRestart 겹침 누락·빈 패턴 무한 위험, UTF-8 ByteLevel grapheme 분할·이차 비교, Character KMP failure table·겹침·정규 등가를 비교하는 예제
