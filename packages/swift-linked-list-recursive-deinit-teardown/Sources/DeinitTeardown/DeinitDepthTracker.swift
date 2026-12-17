/// Records nested `deinit` depth for a single measurement session.
/// Create a fresh instance per test or demo run. Do not share mutable state globally.
public final class DeinitDepthTracker {
    public private(set) var currentDepth: Int = 0
    public private(set) var maxDepth: Int = 0
    public private(set) var deinitCount: Int = 0

    public init() {}

    public func enterDeinit() {
        currentDepth += 1
        deinitCount += 1
        if currentDepth > maxDepth {
            maxDepth = currentDepth
        }
    }

    public func leaveDeinit() {
        currentDepth -= 1
    }

    /// Counts a `deinit` without adjusting nested depth (for nodes that do not
    /// release `next` inside `deinit`).
    public func recordDeinitCountOnly() {
        deinitCount += 1
    }
}
