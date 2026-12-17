/// Contrast node with no user `deinit`. On this toolchain, dropping a long
/// plain chain does not overflow the main stack.
public final class PlainChainNode {
    public let value: Int
    public var next: PlainChainNode?

    public init(value: Int = 0) {
        self.value = value
    }
}
