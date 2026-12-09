import Domain
import Foundation
import SwiftData

/// `PortfolioRepository` backed by SwiftData.
///
/// `@ModelActor` gives this actor its own `ModelContext`, used only on the actor, so SwiftData objects
/// never cross threads. Every write ends in one `save()`; if it fails, `rollback()` discards all
/// pending changes, so a trade can never update one wallet without the other or without its ledger row.
@ModelActor
actor SwiftDataPortfolioStore: PortfolioRepository {
    func load() throws -> PortfolioSnapshot {
        let wallet = try walletRecord()
        return try snapshot(of: wallet)
    }

    func record(_ execution: TradeExecution) throws {
        let wallet = try walletRecord()
        wallet.usdCents = execution.wallet.usd.rawValue
        wallet.satoshis = execution.wallet.btc.rawValue

        let trade = execution.trade
        modelContext.insert(TradeRecord(
            tradeID: trade.id,
            side: trade.side.rawValue,
            satoshis: trade.btcAmount.rawValue,
            usdCents: trade.usdAmount.rawValue,
            priceCents: trade.price.centsPerBitcoin,
            executedAt: trade.executedAt
        ))
        try saveOrRollback()
    }

    func reset() throws {
        try modelContext.delete(model: TradeRecord.self)
        let wallet = try walletRecord()
        wallet.usdCents = Wallet.starting.usd.rawValue
        wallet.satoshis = Wallet.starting.btc.rawValue
        try saveOrRollback()
    }

    func saveLastKnownPrice(_ tick: PriceTick) throws {
        let wallet = try walletRecord()
        wallet.lastPriceCents = tick.price.centsPerBitcoin
        wallet.lastPriceReceivedAt = tick.receivedAt
        try saveOrRollback()
    }

    // MARK: - Private

    /// The wallet row, created with $10,000 / 0 BTC the first time it is needed.
    /// All access goes through this actor one call at a time, so two rows can never be created.
    private func walletRecord() throws -> WalletRecord {
        if let existing = try modelContext.fetch(FetchDescriptor<WalletRecord>()).first {
            return existing
        }
        let seeded = WalletRecord(
            usdCents: Wallet.starting.usd.rawValue,
            satoshis: Wallet.starting.btc.rawValue
        )
        modelContext.insert(seeded)
        try saveOrRollback()
        return seeded
    }

    private func snapshot(of wallet: WalletRecord) throws -> PortfolioSnapshot {
        let newestFirst = FetchDescriptor<TradeRecord>(sortBy: [SortDescriptor(\.executedAt, order: .reverse)])
        let trades = try modelContext.fetch(newestFirst).compactMap(Self.trade(from:))

        var lastKnownPrice: PriceTick?
        if let cents = wallet.lastPriceCents,
           let receivedAt = wallet.lastPriceReceivedAt,
           let price = Price(centsPerBitcoin: cents) {
            lastKnownPrice = PriceTick(price: price, receivedAt: receivedAt)
        }

        return PortfolioSnapshot(
            wallet: Wallet(usd: USDCents(wallet.usdCents), btc: Satoshis(wallet.satoshis)),
            trades: trades,
            lastKnownPrice: lastKnownPrice
        )
    }

    /// Returns nil for a row that cannot be a valid trade (it is skipped rather than crashing the app).
    private static func trade(from record: TradeRecord) -> Trade? {
        guard let side = TradeSide(rawValue: record.side),
              let price = Price(centsPerBitcoin: record.priceCents) else { return nil }
        return Trade(
            id: record.tradeID,
            side: side,
            btcAmount: Satoshis(record.satoshis),
            usdAmount: USDCents(record.usdCents),
            price: price,
            executedAt: record.executedAt
        )
    }

    private func saveOrRollback() throws {
        do {
            try modelContext.save()
        } catch {
            modelContext.rollback()
            throw error
        }
    }
}
