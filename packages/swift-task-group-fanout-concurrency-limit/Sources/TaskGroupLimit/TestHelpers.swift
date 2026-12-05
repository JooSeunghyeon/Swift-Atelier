import Foundation

public actor CompletionRecorder {
    private var completions: [(Int, Int)] = []
    
    public init() {}
    
    public func record(index: Int, value: Int) {
        completions.append((index, value))
    }
    
    public func getCompletions() -> [(Int, Int)] {
        return completions
    }
    
    public func getCount() -> Int {
        return completions.count
    }
}

public func waitUntil(maxYields: Int = 100_000, condition: @Sendable () async -> Bool) async -> Bool {
    for _ in 0..<maxYields {
        if await condition() {
            return true
        }
        await Task.yield()
    }
    return false
}
