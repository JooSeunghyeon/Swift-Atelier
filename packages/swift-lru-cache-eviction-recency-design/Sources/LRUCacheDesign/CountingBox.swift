/// Reference-counted probe value used to measure deinit / leak counts.
public final class CountingBox: @unchecked Sendable {
    nonisolated(unsafe) public static var liveCount: Int = 0
    nonisolated(unsafe) public static var deinitCount: Int = 0

    public let id: Int

    public init(id: Int) {
        self.id = id
        CountingBox.liveCount += 1
    }

    deinit {
        CountingBox.liveCount -= 1
        CountingBox.deinitCount += 1
    }

    public static func resetCounters() {
        liveCount = 0
        deinitCount = 0
    }
}
