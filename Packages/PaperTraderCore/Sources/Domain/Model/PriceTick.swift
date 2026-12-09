import Foundation

/// The latest live price and when this device received it.
///
/// `receivedAt` is the local clock, not Binance's timestamp, so the "is this price stale?"
/// check cannot be fooled by a skewed server clock.
public struct PriceTick: Hashable, Sendable {
    public let price: Price
    public let receivedAt: Date

    public init(price: Price, receivedAt: Date) {
        self.price = price
        self.receivedAt = receivedAt
    }

    /// True if the tick is older than `maxAge` seconds at `now`.
    public func isStale(at now: Date, maxAge: TimeInterval) -> Bool {
        now.timeIntervalSince(receivedAt) > maxAge
    }
}
