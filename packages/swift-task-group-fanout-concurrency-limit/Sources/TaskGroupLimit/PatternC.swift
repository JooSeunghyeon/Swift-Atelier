import Foundation

public func processChunkedBatch(
    items: [Int],
    resource: LimitedResource,
    gate: Gate,
    recorder: CompletionRecorder? = nil
) async -> [Int] {
    guard items.isEmpty == false else {
        return []
    }
    let capacity = resource.capacity
    var allResults: [Int] = []
    var index = 0
    while index < items.count {
        let chunkEndIndex = min(index + capacity, items.count)
        let chunk = Array(items[index..<chunkEndIndex])
        let chunkStartIndex = index
        await withTaskGroup(of: (Int, Int).self) { group in
            for (offset, item) in chunk.enumerated() {
                let itemIndex = chunkStartIndex + offset
                group.addTask {
                    do {
                        try await resource.acquire(index: itemIndex)
                        await gate.waitFor(index: itemIndex)
                        await resource.release()
                        let value = item * 2
                        await recorder?.record(index: itemIndex, value: value)
                        return (itemIndex, value)
                    } catch {
                        return (itemIndex, -1)
                    }
                }
            }
            var chunkResults: [(Int, Int)] = []
            for await result in group {
                chunkResults.append(result)
            }
            chunkResults.sort { $0.0 < $1.0 }
            allResults.append(contentsOf: chunkResults.map { $0.1 })
        }
        index = chunkEndIndex
    }
    return allResults
}
