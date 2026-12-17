/// Correct design: iteratively unlink uniquely referenced successors so each
/// `deinit` stays at constant stack depth. Shared successors are left intact.
///
/// Uniqueness is checked on the `Optional` holder itself. Binding the class
/// into a second local first would keep an extra retain and make the check fail.
public final class IterativeChainNode {
    public let value: Int
    public var next: IterativeChainNode?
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
        while isKnownUniquelyReferenced(&node) {
            let successor = node!.next
            node!.next = nil
            node = successor
        }
    }
}
