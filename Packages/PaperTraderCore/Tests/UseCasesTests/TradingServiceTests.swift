import Foundation
import Testing
import Domain
@testable import UseCases

@Suite("TradingService")
struct TradingServiceTests {
    /// The clock the service sees: 2 seconds after the tick, so the price is fresh.
    let now: @Sendable () -> Date = { Date(timeIntervalSince1970: 1_002) }

    func tick(receivedAt seconds: TimeInterval = 1_000) throws -> PriceTick {
        PriceTick(price: try #require(Price(centsPerBitcoin: 5_000_000)), receivedAt: Date(timeIntervalSince1970: seconds))
    }

    @Test("A buy updates the wallet, adds the ledger row and saves it")
    func placesOrder() async throws {
        let repository = FakePortfolioRepository()
        let service = TradingService(repository: repository, now: now)
        _ = try await service.loadPortfolio()

        let confirmation = try await service.placeOrder(side: .buy, amount: .usd(USDCents(10_000)), at: try tick())

        #expect(confirmation.portfolio.wallet == Wallet(usd: USDCents(990_000), btc: Satoshis(200_000)))
        #expect(confirmation.trade.price.centsPerBitcoin == 5_000_000)  // the locked price
        #expect(confirmation.portfolio.trades == [confirmation.trade])
        #expect(await repository.recorded.count == 1)
    }

    @Test("A price older than 5 seconds is refused and nothing is saved")
    func refusesStalePrice() async throws {
        let repository = FakePortfolioRepository()
        let service = TradingService(repository: repository, now: now)
        _ = try await service.loadPortfolio()
        let staleTick = try tick(receivedAt: 996)  // 6 seconds old

        await #expect(throws: OrderError.stalePrice) {
            try await service.placeOrder(side: .buy, amount: .usd(USDCents(10_000)), at: staleTick)
        }
        #expect(await repository.recorded.isEmpty)
    }

    @Test func requiresLoadedPortfolio() async throws {
        let service = TradingService(repository: FakePortfolioRepository(), now: now)
        let fresh = try tick()
        await #expect(throws: OrderError.portfolioNotLoaded) {
            try await service.placeOrder(side: .buy, amount: .usd(USDCents(10_000)), at: fresh)
        }
    }

    @Test("Engine rejections are passed through")
    func passesThroughRejections() async throws {
        let service = TradingService(repository: FakePortfolioRepository(), now: now)
        _ = try await service.loadPortfolio()
        let fresh = try tick()
        await #expect(throws: OrderError.rejected(.insufficientBTC(available: .zero, required: Satoshis(100_000)))) {
            try await service.placeOrder(side: .sell, amount: .btc(Satoshis(100_000)), at: fresh)
        }
    }

    @Test("If saving fails, the in-memory wallet is unchanged")
    func saveFailureChangesNothing() async throws {
        let repository = FakePortfolioRepository()
        let service = TradingService(repository: repository, now: now)
        _ = try await service.loadPortfolio()
        await repository.failNextRecord()
        let fresh = try tick()

        await #expect(throws: OrderError.saveFailed) {
            try await service.placeOrder(side: .buy, amount: .usd(USDCents(10_000)), at: fresh)
        }

        // The next order still starts from $10,000.
        let confirmation = try await service.placeOrder(side: .buy, amount: .usd(USDCents(10_000)), at: fresh)
        #expect(confirmation.portfolio.wallet.usd == USDCents(990_000))
    }

    @Test("A second order while the first is saving is refused (double-tap protection)")
    func serializesOrders() async throws {
        let gate = Gate()
        let repository = FakePortfolioRepository(gate: gate)
        let service = TradingService(repository: repository, now: now)
        _ = try await service.loadPortfolio()
        let fresh = try tick()

        let first = Task {
            try await service.placeOrder(side: .buy, amount: .usd(USDCents(10_000)), at: fresh)
        }
        while !(await repository.isRecording) {
            await Task.yield()
        }

        await #expect(throws: OrderError.orderInProgress) {
            try await service.placeOrder(side: .buy, amount: .usd(USDCents(10_000)), at: fresh)
        }

        await gate.open()
        let confirmation = try await first.value
        #expect(confirmation.portfolio.wallet.usd == USDCents(990_000))
        #expect(await repository.recorded.count == 1)
    }

    @Test("Reset restores $10,000 / 0 BTC with an empty ledger")
    func resetAccount() async throws {
        let service = TradingService(repository: FakePortfolioRepository(), now: now)
        _ = try await service.loadPortfolio()
        _ = try await service.placeOrder(side: .buy, amount: .usd(USDCents(10_000)), at: try tick())

        let portfolio = try await service.resetAccount()

        #expect(portfolio.wallet == .starting)
        #expect(portfolio.trades.isEmpty)
    }
}

@Suite("LastPriceRecorder")
struct LastPriceRecorderTests {
    @Test("Saves at most once per interval")
    func throttles() async throws {
        let repository = FakePortfolioRepository()
        let recorder = LastPriceRecorder(repository: repository, minimumInterval: 15)
        let price = try #require(Price(centsPerBitcoin: 5_000_000))

        for second in [0, 2, 14, 15, 20, 31] {
            await recorder.record(PriceTick(price: price, receivedAt: Date(timeIntervalSince1970: TimeInterval(second))))
        }

        let saved = await repository.savedPrices.map { Int($0.receivedAt.timeIntervalSince1970) }
        #expect(saved == [0, 15, 31])
    }
}
