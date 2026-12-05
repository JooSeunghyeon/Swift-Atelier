import Foundation

public actor Gate {
    private var continuations: [Int: CheckedContinuation<Void, Never>] = [:]
    private var released: Set<Int> = []
    
    public init() {}
    
    public func waitFor(index: Int) async {
        if released.contains(index) {
            return
        }
        await withCheckedContinuation { continuation in
            continuations[index] = continuation
        }
    }
    
    public func release(index: Int) {
        released.insert(index)
        if let continuation = continuations.removeValue(forKey: index) {
            continuation.resume()
        }
    }
    
    public func releaseAll() {
        for (index, continuation) in continuations {
            released.insert(index)
            continuation.resume()
        }
        continuations.removeAll()
    }
}
