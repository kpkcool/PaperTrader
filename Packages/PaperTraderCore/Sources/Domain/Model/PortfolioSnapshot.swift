/// The user's saved portfolio: balances, trade ledger, and the last price seen (for offline display).
public struct PortfolioSnapshot: Hashable, Sendable {
    public var wallet: Wallet
    /// Newest first.
    public var trades: [Trade]
    /// Last live price saved to disk, so the portfolio value can be shown when the app starts offline.
    public var lastKnownPrice: PriceTick?

    public init(wallet: Wallet, trades: [Trade], lastKnownPrice: PriceTick?) {
        self.wallet = wallet
        self.trades = trades
        self.lastKnownPrice = lastKnownPrice
    }
}
