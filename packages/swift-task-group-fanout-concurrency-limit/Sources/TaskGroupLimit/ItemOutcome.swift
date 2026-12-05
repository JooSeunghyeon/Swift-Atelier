import Foundation

public enum ItemOutcome: Sendable, Equatable {
    case done(index: Int, value: Int)
    case rejected(index: Int)
}
