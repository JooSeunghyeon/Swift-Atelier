import Foundation

public func processSlidingWindow(
    items: [Int],
    resource: LimitedResource,
    gate: Gate,
    recorder: CompletionRecorder? = nil
) async -> [Int] {
    guard items.isEmpty == false else {
        return []
    }
    let capacity = resource.capacity
    return await withTaskGroup(of: (Int, Int).self) { group in
        var nextIndex = 0
        while nextIndex < min(capacity, items.count) {
            let index = nextIndex
            group.addTask {
                do {
                    try await resource.acquire(index: index)
                    await gate.waitFor(index: index)
                    await resource.release()
                    let value = items[index] * 2
                    await recorder?.record(index: index, value: value)
                    return (index, value)
                } catch {
                    return (index, -1)
                }
            }
            nextIndex += 1
        }
        var results: [(Int, Int)] = []
        while let result = await group.next() {
            results.append(result)
            if nextIndex < items.count {
                let index = nextIndex
                group.addTask {
                    do {
                        try await resource.acquire(index: index)
                        await gate.waitFor(index: index)
                        await resource.release()
                        let value = items[index] * 2
                        await recorder?.record(index: index, value: value)
                        return (index, value)
                    } catch {
                        return (index, -1)
                    }
                }
                nextIndex += 1
            }
        }
        results.sort { $0.0 < $1.0 }
        return results.map { $0.1 }
    }
}
