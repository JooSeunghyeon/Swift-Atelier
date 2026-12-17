/// Failure design: releasing `next` inside `deinit` nests child `deinit` calls
/// on the same stack frame chain. Long chains overflow the stack.
public final class RecursiveChainNode {
    public let value: Int
    public var next: RecursiveChainNode?
    public let tracker: DeinitDepthTracker

    public init(value: Int = 0, tracker: DeinitDepthTracker) {
        self.value = value
        self.tracker = tracker
    }

    deinit {
        tracker.enterDeinit()
        next = nil
        tracker.leaveDeinit()
    }
}
