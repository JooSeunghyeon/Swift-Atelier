import Foundation

public func processCompletionOrder(
    items: [Int],
    resource: LimitedResource,
    gate: Gate
) async -> [Int] {
    await withTaskGroup(of: (Int, Int).self) { group in
        for (index, item) in items.enumerated() {
            group.addTask {
                do {
                    try await resource.acquire(index: index)
                } catch {
                }
                await gate.waitFor(index: index)
                await resource.release()
                return (index, item * 2)
            }
        }
        var results: [Int] = []
        for await (_, value) in group {
            results.append(value)
        }
        return results
    }
}
