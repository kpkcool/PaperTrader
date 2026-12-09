import Domain

/// A `PortfolioRepository` that keeps everything in memory and cannot fail.
///
/// Used for SwiftUI previews, and as a fallback if the on-device database cannot be opened,
/// so the app still works (without saving) instead of crashing.
public actor InMemoryPortfolioRepository: PortfolioRepository {
    private var snapshot = PortfolioSnapshot(wallet: .starting, trades: [], lastKnownPrice: nil)

    public init() {}

    public func load() -> PortfolioSnapshot {
        snapshot
    }

    public func record(_ execution: TradeExecution) {
        snapshot.wallet = execution.wallet
        snapshot.trades.insert(execution.trade, at: 0)
    }

    public func reset() {
        snapshot.wallet = .starting
        snapshot.trades = []
    }

    public func saveLastKnownPrice(_ tick: PriceTick) {
        snapshot.lastKnownPrice = tick
    }
}
