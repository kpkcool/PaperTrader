//
//  TradeViewModel.swift
//  PaperTrader
//

import Domain
import Foundation
import Observation
import UseCases

/// State for the Trade screen: the order form, plus read-only views of the shared market and portfolio.
@Observable
final class TradeViewModel {
    let market: MarketStore
    let portfolio: PortfolioStore

    var side: TradeSide = .buy
    /// What the user typed, in `unit`.
    var amountText = ""
    var unit: OrderAmount.Unit = .usd

    private(set) var isExecuting = false
    /// The last successful trade, shown as a confirmation with its locked price.
    private(set) var lastTrade: Trade?
    private(set) var errorMessage: String?
    /// Bumped on every failed order, so the view can play an error haptic.
    private(set) var failureCount = 0

    init(market: MarketStore, portfolio: PortfolioStore) {
        self.market = market
        self.portfolio = portfolio
    }

    // MARK: - Derived state

    var livePrice: Price? { market.snapshot.lastTick?.price }
    var wallet: Wallet? { portfolio.portfolio?.wallet }

    var hasAmount: Bool { !amountText.trimmingCharacters(in: .whitespaces).isEmpty }

    var canSubmit: Bool { waitingReason == nil && hasAmount && !isExecuting }

    /// Something the app is still waiting for before any order is possible, shown on the button.
    /// An empty amount is not listed here: the button just stays disabled until one is typed.
    var waitingReason: String? {
        if livePrice == nil { return "Waiting for live price…" }
        if wallet == nil { return "Loading portfolio…" }
        return nil
    }

    /// The trade the user closed the confirmation for. Kept separate from `lastTrade`, which also drives
    /// the success haptic: clearing `lastTrade` would count as a change and buzz again.
    private var dismissedTradeID: UUID?

    /// `lastTrade`, while it is still the newest trade (a reset from Settings removes it) and not dismissed.
    var confirmation: Trade? {
        guard let lastTrade, lastTrade.id != dismissedTradeID,
              portfolio.portfolio?.trades.first?.id == lastTrade.id else { return nil }
        return lastTrade
    }

    /// Live price minus the open of the first candle on the chart (about one hour ago).
    var hourChange: (difference: USDCents, reference: USDCents)? {
        guard let price = livePrice,
              let first = market.snapshot.candles.suffix(CandlestickChart.visibleCount).first else { return nil }
        let reference = USDCents(first.open.centsPerBitcoin)
        guard let difference = USDCents(price.centsPerBitcoin).subtracting(reference) else { return nil }
        return (difference, reference)
    }

    /// The other side of the order at the live price, e.g. "≈ 0.00200000 BTC" for "$100".
    var estimate: String? {
        guard let price = livePrice, let amount = try? OrderAmount(parsing: normalizedAmountText, unit: unit),
              amount.isPositive else { return nil }
        switch amount {
        case .usd(let usd):
            return price.bitcoinAmount(for: usd, rounding: .down).map { "≈ " + MoneyFormat.btc($0) }
        case .btc(let btc):
            return price.usdValue(of: btc, rounding: .down).map { "≈ " + MoneyFormat.usd($0) }
        }
    }

    /// What the selected side spends: USD when buying, BTC when selling.
    var availableText: String? {
        guard let wallet else { return nil }
        return switch side {
        case .buy: "\(MoneyFormat.usd(wallet.usd)) available"
        case .sell: "\(MoneyFormat.btc(wallet.btc)) available"
        }
    }

    // MARK: - Actions

    func toggleUnit() {
        unit = unit == .usd ? .btc : .usd
        // An amount typed as dollars means something else as bitcoin, so start fresh.
        amountText = ""
        errorMessage = nil
    }

    func dismissConfirmation() {
        dismissedTradeID = lastTrade?.id
    }

    func sideChanged() {
        errorMessage = nil
    }

    /// Fills a share of what the selected side spends: buying uses USD, selling uses BTC.
    /// Rounded down, so 100% is exactly the balance and never more.
    func fill(percent: Int64) {
        guard let wallet else { return }
        switch side {
        case .buy:
            unit = .usd
            amountText = MoneyFormat.plain(USDCents(Self.share(of: wallet.usd.rawValue, percent: percent)))
        case .sell:
            unit = .btc
            amountText = MoneyFormat.plain(Satoshis(Self.share(of: wallet.btc.rawValue, percent: percent)))
        }
        errorMessage = nil
    }

    func submit() async {
        // Lock the execution price at the moment of the tap. Ticks that arrive while the order
        // is being saved do not change it.
        guard let tick = market.snapshot.lastTick else {
            fail("Waiting for the live price…")
            return
        }

        let amount: OrderAmount
        do throws(TradeError) {
            amount = try OrderAmount(parsing: normalizedAmountText, unit: unit)
        } catch {
            fail(error.message)
            return
        }

        errorMessage = nil
        isExecuting = true
        defer { isExecuting = false }

        do throws(OrderError) {
            lastTrade = try await portfolio.placeOrder(side: side, amount: amount, at: tick)
            amountText = ""
        } catch {
            fail(error.message)
        }
    }

    // MARK: - Private

    private func fail(_ message: String) {
        errorMessage = message
        failureCount += 1
    }

    /// `value × percent / 100`, rounded down, split so the multiplication cannot overflow.
    private static func share(of value: Int64, percent: Int64) -> Int64 {
        value / 100 * percent + value % 100 * percent / 100
    }

    /// The keypad shows the region's decimal separator; the parser expects ".".
    private var normalizedAmountText: String {
        guard Locale.current.decimalSeparator == "," else { return amountText }
        return amountText.replacingOccurrences(of: ",", with: ".")
    }
}
