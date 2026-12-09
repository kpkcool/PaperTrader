import Foundation
import Testing
@testable import DataLayer
import Domain

@Suite("SwiftData portfolio store")
struct PortfolioStoreTests {
    @Test("First load creates the $10,000 / 0 BTC wallet, exactly once")
    func seedsOnce() async throws {
        let store = try PortfolioStorage.makeRepository(location: .inMemory)

        let first = try await store.load()
        #expect(first.wallet == .starting)
        #expect(first.trades.isEmpty)

        // After a trade, loading again must not re-seed.
        try await store.record(try tradeExecution(.buy, .usd(USDCents(10_000)), priceCents: 5_000_000, wallet: first.wallet))
        let second = try await store.load()
        #expect(second.wallet == Wallet(usd: USDCents(990_000), btc: Satoshis(200_000)))
    }

    @Test("A trade saves both balances and the ledger row together")
    func recordsTrade() async throws {
        let store = try PortfolioStorage.makeRepository(location: .inMemory)
        let start = try await store.load()
        let buy = try tradeExecution(.buy, .usd(USDCents(10_000)), priceCents: 5_000_000, wallet: start.wallet)

        try await store.record(buy)
        let loaded = try await store.load()

        #expect(loaded.wallet == buy.wallet)
        #expect(loaded.trades == [buy.trade])
    }

    @Test("Trades load newest first")
    func ledgerOrder() async throws {
        let store = try PortfolioStorage.makeRepository(location: .inMemory)
        let start = try await store.load()
        let price = try #require(Price(centsPerBitcoin: 5_000_000))
        let engine = TradingEngine()

        let first = try engine.execute(side: .buy, amount: .usd(USDCents(10_000)), price: price, wallet: start.wallet,
                                       executedAt: Date(timeIntervalSince1970: 100))
        try await store.record(first)
        let second = try engine.execute(side: .sell, amount: .btc(Satoshis(100_000)), price: price, wallet: first.wallet,
                                        executedAt: Date(timeIntervalSince1970: 200))
        try await store.record(second)

        let loaded = try await store.load()
        #expect(loaded.trades.map(\.id) == [second.trade.id, first.trade.id])
    }

    @Test("Reset deletes trades and restores the starting wallet")
    func reset() async throws {
        let store = try PortfolioStorage.makeRepository(location: .inMemory)
        let start = try await store.load()
        try await store.record(try tradeExecution(.buy, .usd(USDCents(10_000)), priceCents: 5_000_000, wallet: start.wallet))

        try await store.reset()
        let loaded = try await store.load()

        #expect(loaded.wallet == .starting)
        #expect(loaded.trades.isEmpty)
    }

    @Test("Remembers the last known price")
    func lastKnownPrice() async throws {
        let store = try PortfolioStorage.makeRepository(location: .inMemory)
        let tick = PriceTick(price: try #require(Price(centsPerBitcoin: 9_712_345)), receivedAt: Date(timeIntervalSince1970: 500))

        try await store.saveLastKnownPrice(tick)

        #expect(try await store.load().lastKnownPrice == tick)
    }

    @Test("Wallet, ledger and last price survive an app restart (a new container on the same file)")
    func survivesRestart() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let file = directory.appendingPathComponent("Portfolio.store")
        let tick = PriceTick(price: try #require(Price(centsPerBitcoin: 9_712_345)), receivedAt: Date(timeIntervalSince1970: 500))

        let buy: TradeExecution
        do {
            let firstLaunch = try PortfolioStorage.makeRepository(location: .file(file))
            let start = try await firstLaunch.load()
            buy = try tradeExecution(.buy, .usd(USDCents(10_000)), priceCents: 5_000_000, wallet: start.wallet)
            try await firstLaunch.record(buy)
            try await firstLaunch.saveLastKnownPrice(tick)
        }

        let secondLaunch = try PortfolioStorage.makeRepository(location: .file(file))
        let restored = try await secondLaunch.load()

        #expect(restored.wallet == buy.wallet)
        #expect(restored.trades == [buy.trade])
        #expect(restored.lastKnownPrice == tick)
    }
}
