import Foundation

public enum ResourceError: Error, Equatable {
    case capacityExceeded
    case invalidCapacity
}

public actor LimitedResource {
    public nonisolated let capacity: Int
    private var inFlight: Int = 0
    private var maxInFlight: Int = 0
    private var acceptedCount: Int = 0
    private var rejectedCount: Int = 0
    private var completedCount: Int = 0
    private var startOrder: [Int] = []
    
    public init(capacity: Int) throws {
        guard capacity > 0 else {
            throw ResourceError.invalidCapacity
        }
        self.capacity = capacity
    }
    
    public func acquire(index: Int) async throws {
        guard inFlight < capacity else {
            rejectedCount += 1
            throw ResourceError.capacityExceeded
        }
        inFlight += 1
        acceptedCount += 1
        startOrder.append(index)
        if inFlight > maxInFlight {
            maxInFlight = inFlight
        }
    }
    
    public func release() {
        precondition(inFlight > 0, "inFlight must be positive before release")
        inFlight -= 1
        completedCount += 1
    }
    
    public func getMaxInFlight() -> Int {
        return maxInFlight
    }
    
    public func getAcceptedCount() -> Int {
        return acceptedCount
    }
    
    public func getRejectedCount() -> Int {
        return rejectedCount
    }
    
    public func getInFlight() -> Int {
        return inFlight
    }
    
    public func getStartOrder() -> [Int] {
        return startOrder
    }
    
    public func getCompletedCount() -> Int {
        return completedCount
    }
}
