import Foundation

public func processCompletionOrder(
    items: [Int],
    resource: LimitedResource,
    gate: Gate,
    recorder: CompletionRecorder? = nil
) async -> [Int] {
    await withTaskGroup(of: (Int, Int).self) { group in
        for (index, item) in items.enumerated() {
            group.addTask {
                do {
                    try await resource.acquire(index: index)
                    await gate.waitFor(index: index)
                    await resource.release()
                    let value = item * 2
                    await recorder?.record(index: index, value: value)
                    return (index, value)
                } catch {
                    return (index, -1)
                }
            }
        }
        var results: [Int] = []
        for await (_, value) in group {
            results.append(value)
        }
        return results
    }
}
