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
    /// Confirms a filled order with its locked execution price. A toast (not a card in the form) so it
    /// is seen without scrolling; the trade itself is kept in History.
    var toast: Toast?
    private(set) var errorMessage: String?
    /// Bumped on every failed order, so the view can play an error haptic.
    private(set) var failureCount = 0

    init(market: MarketStore, portfolio: PortfolioStore) {
        self.market = market
        self.portfolio = portfolio
    }

    // MARK: - Derived state

    var livePrice: Price? { market.snapshot.lastTick?.price }

    /// Price for the header: the latest tick seen, or the last price saved to disk (app started offline).
    var displayedTick: PriceTick? { market.snapshot.lastTick ?? portfolio.portfolio?.lastKnownPrice }

    /// Only while the stream is connected. Otherwise the header shows the price as "last known".
    var isPriceLive: Bool { market.snapshot.connection == .live && market.snapshot.lastTick != nil }
    var wallet: Wallet? { portfolio.portfolio?.wallet }

    /// Whether the selected side has anything to spend (USD to buy, BTC to sell). With nothing to spend,
    /// the 25/50/75/Max chips would only fill "0".
    var hasBalanceToSpend: Bool {
        guard let wallet else { return false }
        return switch side {
        case .buy: wallet.usd.isPositive
        case .sell: wallet.btc.isPositive
        }
    }

    var hasAmount: Bool { !amountText.trimmingCharacters(in: .whitespaces).isEmpty }

    func canSubmit(at now: Date) -> Bool {
        waitingReason(at: now) == nil && hasAmount && !isExecuting
    }

    /// Something the app is still waiting for before any order is possible, shown on the button.
    /// An empty amount is not listed here: the button just stays disabled until one is typed.
    ///
    /// Takes the time from the view's once-a-second timeline, so the button greys out by itself when
    /// ticks stop (e.g. the socket dropped) without any new state arriving to trigger a redraw.
    func waitingReason(at now: Date) -> String? {
        guard let tick = market.snapshot.lastTick,
              !tick.isStale(at: now, maxAge: TradingService.maxPriceAge) else {
            return L10n.Trade.waitingForLivePrice
        }
        if wallet == nil {
            return portfolio.loadFailed ? L10n.Trade.portfolioUnavailable : L10n.Trade.loadingPortfolio
        }
        return nil
    }

    /// Live price minus the open of the first candle on the chart (about one hour ago).
    var hourChange: (difference: USDCents, reference: USDCents)? {
        // Needs real history: with only a candle or two the "1h" change would be measured from minutes ago.
        guard let price = livePrice, market.snapshot.historyError == nil,
              let first = market.snapshot.candles.suffix(CandlestickChart.visibleCount).first,
              market.snapshot.candles.count > 1 else { return nil }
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
            return price.bitcoinAmount(for: usd, rounding: .down).map { L10n.Common.approximately(MoneyFormat.btc($0)) }
        case .btc(let btc):
            return price.usdValue(of: btc, rounding: .down).map { L10n.Common.approximately(MoneyFormat.usd($0)) }
        }
    }

    /// What the selected side spends: USD when buying, BTC when selling.
    var availableText: String? {
        guard let wallet else { return nil }
        return switch side {
        case .buy: L10n.Trade.available(MoneyFormat.usd(wallet.usd))
        case .sell: L10n.Trade.available(MoneyFormat.btc(wallet.btc))
        }
    }

    // MARK: - Actions

    /// Switches between entering USD and BTC, converting what is typed at the live price
    /// (rounded down, so the converted amount is never worth more than the original).
    /// Without a live price, or if the text is not a valid number, the field is cleared.
    func toggleUnit() {
        let newUnit: OrderAmount.Unit = unit == .usd ? .btc : .usd
        defer {
            unit = newUnit
            errorMessage = nil
        }
        guard hasAmount else { return }
        guard let price = livePrice,
              let amount = try? OrderAmount(parsing: normalizedAmountText, unit: unit) else {
            amountText = ""
            return
        }
        switch amount {
        case .usd(let usd):
            amountText = price.bitcoinAmount(for: usd, rounding: .down).map { MoneyFormat.plain($0) } ?? ""
        case .btc(let btc):
            amountText = price.usdValue(of: btc, rounding: .down).map { MoneyFormat.plain($0) } ?? ""
        }
    }

    func sideChanged() {
        errorMessage = nil
    }

    /// Fills `percent` of what the selected side spends (USD when buying, BTC when selling),
    /// shown in the unit the user chose. E.g. "Sell 75%" in USD mode fills the dollar value of 75% of
    /// the BTC balance. Rounded down, so it never asks for more than the balance.
    ///
    /// Max (100%) switches to the spending currency and fills the exact balance: a converted maximum
    /// could round one unit above the balance and be rejected.
    func fill(percent: Int64) {
        guard let wallet else { return }
        errorMessage = nil
        if percent == 100 {
            unit = side == .buy ? .usd : .btc
        }

        switch (side, unit) {
        case (.buy, .usd):
            amountText = MoneyFormat.plain(USDCents(Self.share(of: wallet.usd.rawValue, percent: percent)))
        case (.sell, .btc):
            amountText = MoneyFormat.plain(Satoshis(Self.share(of: wallet.btc.rawValue, percent: percent)))
        case (.buy, .btc):
            let dollars = USDCents(Self.share(of: wallet.usd.rawValue, percent: percent))
            guard let sats = livePrice?.bitcoinAmount(for: dollars, rounding: .down) else { return }
            amountText = MoneyFormat.plain(sats)
        case (.sell, .usd):
            let sats = Satoshis(Self.share(of: wallet.btc.rawValue, percent: percent))
            guard let dollars = livePrice?.usdValue(of: sats, rounding: .down) else { return }
            amountText = MoneyFormat.plain(dollars)
        }
    }

    func submit() async {
        // Lock the execution price at the moment of the tap. Ticks that arrive while the order
        // is being saved do not change it.
        guard let tick = market.snapshot.lastTick else {
            fail(L10n.Trade.noLivePriceError)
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
            let trade = try await portfolio.placeOrder(side: side, amount: amount, at: tick)
            amountText = ""
            toast = Toast(message: Self.filledMessage(for: trade), style: .success)
        } catch {
            fail(error.message)
        }
    }

    // MARK: - Private

    private func fail(_ message: String) {
        errorMessage = message
        failureCount += 1
    }

    /// "Bought 0.00741604 BTC at $47,405.34": what was filled and at which (locked) price.
    private static func filledMessage(for trade: Trade) -> String {
        let bitcoin = MoneyFormat.btc(trade.btcAmount)
        let price = MoneyFormat.usd(trade.price)
        return switch trade.side {
        case .buy: L10n.Trade.boughtToast(bitcoin, price)
        case .sell: L10n.Trade.soldToast(bitcoin, price)
        }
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
