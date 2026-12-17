/// Contrast node whose `deinit` increments a counter only and does not touch
/// `next`. On this toolchain, dropping a long counting-only chain does not
/// overflow the main stack.
public final class CountingOnlyChainNode {
    public let value: Int
    public var next: CountingOnlyChainNode?
    public let tracker: DeinitDepthTracker

    public init(value: Int = 0, tracker: DeinitDepthTracker) {
        self.value = value
        self.tracker = tracker
    }

    deinit {
        tracker.recordDeinitCountOnly()
    }
}
