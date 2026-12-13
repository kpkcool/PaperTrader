import Domain
import Foundation

/// Why an order did not go through.
public enum OrderError: Error, Hashable, Sendable {
    /// The engine rejected it (amount, minimum, balance, ...).
    case rejected(TradeError)
    /// The live price is older than `TradingService.maxPriceAge`, e.g. the socket is reconnecting.
    case stalePrice
    /// Another order or a reset is still being saved.
    case orderInProgress
    /// `loadPortfolio()` has not completed yet.
    case portfolioNotLoaded
    /// Saving to the database failed. Nothing changed: the database rolled back and memory was not updated.
    case saveFailed
}

/// The outcome of a successful order: the ledger row (with the locked price) and the new portfolio.
public struct OrderConfirmation: Hashable, Sendable {
    public let trade: Trade
    public let portfolio: PortfolioSnapshot
}

/// Places market orders: checks the price is fresh, runs the engine, and saves the result.
///
/// It is an actor so orders run one at a time. Actors are re-entrant, though: while one order is
/// suspended at `await repository.record(...)`, a second call could enter and read the old balance.
/// The `isBusy` flag closes that gap, so a double tap can never spend the same balance twice.
public actor TradingService {
    /// Orders are refused if the live price is older than this many seconds.
    public static let maxPriceAge: TimeInterval = 5

    private let repository: any PortfolioRepository
    private let engine: TradingEngine
    private let now: @Sendable () -> Date

    private var portfolio: PortfolioSnapshot?
    private var isBusy = false

    public init(
        repository: any PortfolioRepository,
        engine: TradingEngine = TradingEngine(),
        now: @escaping @Sendable () -> Date = { Date() }
    ) {
        self.repository = repository
        self.engine = engine
        self.now = now
    }

    /// Loads the saved portfolio (creating the $10,000 wallet on first launch).
    public func loadPortfolio() async throws -> PortfolioSnapshot {
        let loaded = try await repository.load()
        portfolio = loaded
        return loaded
    }

    /// Executes a market order at `tick.price`.
    ///
    /// - Parameter tick: the live price the user saw when they tapped. The caller reads it at tap time
    ///   and passes it in, so the price is locked even if newer ticks arrive while this runs.
    public func placeOrder(
        side: TradeSide,
        amount: OrderAmount,
        at tick: PriceTick
    ) async throws(OrderError) -> OrderConfirmation {
        guard !isBusy else { throw .orderInProgress }
        guard let current = portfolio else { throw .portfolioNotLoaded }
        guard !tick.isStale(at: now(), maxAge: Self.maxPriceAge) else { throw .stalePrice }

        isBusy = true
        defer { isBusy = false }

        let execution: TradeExecution
        do throws(TradeError) {
            execution = try engine.execute(
                side: side, amount: amount, price: tick.price, wallet: current.wallet, executedAt: now()
            )
        } catch {
            throw .rejected(error)
        }

        do {
            try await repository.record(execution)
        } catch {
            throw .saveFailed
        }

        let updated = PortfolioSnapshot(
            wallet: execution.wallet,
            trades: [execution.trade] + current.trades,
            lastKnownPrice: current.lastKnownPrice
        )
        portfolio = updated
        return OrderConfirmation(trade: execution.trade, portfolio: updated)
    }

    /// Deletes all trades and restores $10,000 / 0 BTC.
    public func resetAccount() async throws(OrderError) -> PortfolioSnapshot {
        guard !isBusy else { throw .orderInProgress }
        isBusy = true
        defer { isBusy = false }

        do {
            try await repository.reset()
        } catch {
            throw .saveFailed
        }
        // The reset is saved. Its result is known ($10,000, no trades), so it is built here rather than
        // reloaded: a failing reload must not report an error for a reset that already happened.
        // The last known price is kept, like the database keeps it.
        let fresh = PortfolioSnapshot(wallet: .starting, trades: [], lastKnownPrice: portfolio?.lastKnownPrice)
        portfolio = fresh
        return fresh
    }
}
