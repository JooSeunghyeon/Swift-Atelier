import Foundation

public func processUnlimitedFanOut(
    items: [Int],
    resource: LimitedResource,
    gate: Gate,
    recorder: CompletionRecorder? = nil
) async -> [ItemOutcome] {
    await withTaskGroup(of: ItemOutcome.self) { group in
        for (index, item) in items.enumerated() {
            group.addTask {
                do {
                    try await resource.acquire(index: index)
                    await gate.waitFor(index: index)
                    await resource.release()
                    let value = item * 2
                    await recorder?.record(index: index, value: value)
                    return .done(index: index, value: value)
                } catch {
                    return .rejected(index: index)
                }
            }
        }
        var results: [ItemOutcome] = []
        for await outcome in group {
            results.append(outcome)
        }
        return results
    }
}
