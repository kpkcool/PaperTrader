import Foundation

/// One executed market order: a row in the trade history ledger.
public struct Trade: Identifiable, Hashable, Sendable {
    public let id: UUID
    public let side: TradeSide
    /// Bitcoin bought (buy) or sold (sell).
    public let btcAmount: Satoshis
    /// Dollars paid (buy) or received (sell).
    public let usdAmount: USDCents
    /// The live price the order was locked to when the user tapped.
    public let price: Price
    public let executedAt: Date

    public init(
        id: UUID,
        side: TradeSide,
        btcAmount: Satoshis,
        usdAmount: USDCents,
        price: Price,
        executedAt: Date
    ) {
        self.id = id
        self.side = side
        self.btcAmount = btcAmount
        self.usdAmount = usdAmount
        self.price = price
        self.executedAt = executedAt
    }
}
