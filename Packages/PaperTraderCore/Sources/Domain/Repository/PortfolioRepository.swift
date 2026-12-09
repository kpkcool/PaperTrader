/// On-device storage for wallets and the trade ledger.
public protocol PortfolioRepository: Sendable {
    /// Loads the portfolio. On first launch, creates the $10,000 / 0 BTC wallet first (exactly once).
    func load() async throws -> PortfolioSnapshot

    /// Saves the new balances and the ledger row together in one transaction: both or neither.
    func record(_ execution: TradeExecution) async throws

    /// Deletes all trades and puts the wallet back to $10,000 / 0 BTC, in one transaction.
    func reset() async throws

    /// Remembers the latest live price for showing the portfolio value offline.
    func saveLastKnownPrice(_ tick: PriceTick) async throws
}
