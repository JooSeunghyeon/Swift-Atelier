/// Failure design: iteratively clear `next` without a uniqueness check.
/// Nodes still retained by another list lose their successors, so a shared
/// tail appears truncated from the surviving list.
public final class UncheckedUnlinkNode {
    public let value: Int
    public var next: UncheckedUnlinkNode?
    public let tracker: DeinitDepthTracker

    public init(value: Int = 0, tracker: DeinitDepthTracker) {
        self.value = value
        self.tracker = tracker
    }

    deinit {
        tracker.enterDeinit()
        defer { tracker.leaveDeinit() }
        var node = next
        next = nil
        while node != nil {
            let successor = node!.next
            node!.next = nil
            node = successor
        }
    }
}
