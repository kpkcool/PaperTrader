//
//  PaperTraderTests.swift
//  PaperTraderTests
//
//  App-target tests: display formatting and Trade screen logic. Core logic is tested in the package.
//

import Domain
import Foundation
import Testing
@testable import PaperTrader

@Suite("MoneyFormat")
struct MoneyFormatTests {
    @Test("Plain amounts for the input field: no symbol, no grouping, trailing zeros trimmed")
    func plain() {
        #expect(MoneyFormat.plain(USDCents(990_050)) == "9900.5")
        #expect(MoneyFormat.plain(USDCents(1_000_000)) == "10000")
        #expect(MoneyFormat.plain(Satoshis(200_000)) == "0.002")
        #expect(MoneyFormat.plain(Satoshis(1)) == "0.00000001")
        #expect(MoneyFormat.plain(Satoshis(0)) == "0")
    }

    @Test("Plain amounts parse back to the same value")
    func plainRoundTrips() throws {
        for cents: Int64 in [1, 99, 100, 123_456, 1_000_000] {
            #expect(try OrderAmount(parsing: MoneyFormat.plain(USDCents(cents)), unit: .usd) == .usd(USDCents(cents)))
        }
        for sats: Int64 in [1, 2_005, 33_333_333, 100_000_000] {
            #expect(try OrderAmount(parsing: MoneyFormat.plain(Satoshis(sats)), unit: .btc) == .btc(Satoshis(sats)))
        }
    }

    @Test("Always US dollars with a $ sign")
    func usd() {
        #expect(MoneyFormat.usd(USDCents(1_000_000)) == "$10,000.00")
        #expect(MoneyFormat.signedUSD(USDCents(1_240)) == "+$12.40")
        #expect(MoneyFormat.signedUSD(USDCents(-7)) == "-$0.07")
        if let price = Price(centsPerBitcoin: 4_825_513) {
            #expect(MoneyFormat.usdWholeDollars(price) == "$48,255")
        }
    }

    @Test("A change that rounds to 0.00% has no sign")
    func signedPercent() {
        #expect(MoneyFormat.signedPercent(USDCents(-7), of: USDCents(1_000_000)) == "0.00%")
        #expect(MoneyFormat.signedPercent(USDCents(12_500), of: USDCents(1_000_000)) == "+1.25%")
        #expect(MoneyFormat.signedPercent(USDCents(1), of: .zero) == "–")
    }
}

@MainActor
@Suite("TradeViewModel")
struct TradeViewModelTests {
    private func makeViewModel() async -> TradeViewModel {
        let container = AppContainer.preview()  // in-memory store; the market feed is never started
        await container.portfolioStore.load()
        return TradeViewModel(market: container.marketStore, portfolio: container.portfolioStore)
    }

    @Test("Quick amounts fill a share of USD when buying, rounded down")
    func quickAmountsWhenBuying() async {
        let viewModel = await makeViewModel()

        viewModel.fill(percent: 25)
        #expect(viewModel.unit == .usd)
        #expect(viewModel.amountText == "2500")

        viewModel.fill(percent: 100)
        #expect(viewModel.amountText == "10000")
    }

    @Test("Quick amounts use the BTC balance when selling")
    func quickAmountsWhenSelling() async {
        let viewModel = await makeViewModel()
        viewModel.side = .sell

        viewModel.fill(percent: 100)

        #expect(viewModel.unit == .btc)
        #expect(viewModel.amountText == "0")  // a new account holds no BTC
    }

    @Test("Without a live price the button says it is waiting, and stays disabled")
    func waitingForPrice() async {
        let viewModel = await makeViewModel()
        viewModel.amountText = "100"
        // No live price in tests: the feed is not running.
        #expect(viewModel.waitingReason(at: .now) == "Waiting for live price…")
        #expect(!viewModel.canSubmit(at: .now))
    }

    @Test("Switching between USD and BTC without a live price clears the amount (nothing to convert with)")
    func toggleUnitClearsAmount() async {
        let viewModel = await makeViewModel()
        viewModel.amountText = "100"

        viewModel.toggleUnit()

        #expect(viewModel.unit == .btc)
        #expect(viewModel.amountText.isEmpty)
    }
}

/// When the connection banner appears. Pure logic, so it is tested with fixed times.
@MainActor
@Suite("ConnectionNotice")
struct ConnectionNoticeTests {
    private let start = Date(timeIntervalSince1970: 1_000_000)

    @Test("A first connection shows no banner, unless it is unusually slow")
    func firstConnection() {
        #expect(ConnectionNotice(connection: .connecting, connectingSince: start, now: start.addingTimeInterval(10)) == nil)
        #expect(ConnectionNotice(connection: .connecting, connectingSince: start, now: start.addingTimeInterval(31)) == .delayed)
    }

    @Test("A reconnect waits 5 s, then says reconnecting, then delayed after 30 s")
    func reconnecting() {
        let status = ConnectionStatus.reconnecting(retryIn: .seconds(1))
        #expect(ConnectionNotice(connection: status, connectingSince: start, now: start.addingTimeInterval(2)) == nil)
        #expect(ConnectionNotice(connection: status, connectingSince: start, now: start.addingTimeInterval(10)) == .reconnecting)
        #expect(ConnectionNotice(connection: status, connectingSince: start, now: start.addingTimeInterval(31)) == .delayed)
    }

    @Test("Back online after a long outage: no flash, because the timer starts with the reconnect")
    func backFromOffline() {
        // Offline for a minute, then reconnecting for 1 s: the attempt is what counts, not the outage.
        let reconnectStarted = start.addingTimeInterval(60)
        let status = ConnectionStatus.reconnecting(retryIn: .zero)
        #expect(ConnectionNotice(connection: status, connectingSince: reconnectStarted,
                                 now: reconnectStarted.addingTimeInterval(1)) == nil)
    }

    @Test("Live and idle never show a banner; offline shows it at once")
    func otherStates() {
        #expect(ConnectionNotice(connection: .live, connectingSince: nil, now: start) == nil)
        #expect(ConnectionNotice(connection: .idle, connectingSince: start, now: start.addingTimeInterval(60)) == nil)
        #expect(ConnectionNotice(connection: .offline, connectingSince: start, now: start) == .offline)
    }
}
