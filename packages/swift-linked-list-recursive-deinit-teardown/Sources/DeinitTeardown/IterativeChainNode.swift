/// Correct design: iteratively unlink uniquely referenced successors so each
/// `deinit` stays at constant stack depth. Shared successors are left intact.
///
/// Uniqueness is checked on the `Optional` holder itself.
/// Observed on Swift 6.3 Linux x86_64 with
/// `var cur = next; next = nil; while var n = cur, isKnownUniquelyReferenced(&n) { ... }`:
/// debug (`swiftc`, no `-O`) for 1000 nodes → maxDepth 1000; release (`swiftc -O`) → maxDepth 2.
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
