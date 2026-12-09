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

    /// What the user typed, in `unit`.
    var amountText = ""
    var unit: OrderAmount.Unit = .usd

    /// The side being executed right now; nil when idle. Buttons are disabled while it is set.
    private(set) var executingSide: TradeSide?
    /// The last successful trade, shown as a confirmation with its locked price.
    private(set) var lastTrade: Trade?
    private(set) var errorMessage: String?

    init(market: MarketStore, portfolio: PortfolioStore) {
        self.market = market
        self.portfolio = portfolio
    }

    // MARK: - Derived state

    var livePrice: Price? { market.snapshot.lastTick?.price }
    var wallet: Wallet? { portfolio.portfolio?.wallet }
    var isExecuting: Bool { executingSide != nil }

    var canSubmit: Bool {
        livePrice != nil && wallet != nil && !isExecuting
            && !amountText.trimmingCharacters(in: .whitespaces).isEmpty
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

    // MARK: - Actions

    /// Fills the whole balance of the selected unit: all USD (max buy) or all BTC (max sell).
    func fillMax() {
        guard let wallet else { return }
        amountText = switch unit {
        case .usd: MoneyFormat.plain(wallet.usd)
        case .btc: MoneyFormat.plain(wallet.btc)
        }
        errorMessage = nil
    }

    func unitChanged() {
        // An amount typed as dollars means something else as bitcoin, so start fresh.
        amountText = ""
        errorMessage = nil
    }

    func submit(_ side: TradeSide) async {
        // Lock the execution price at the moment of the tap. Ticks that arrive while the order
        // is being saved do not change it.
        guard let tick = market.snapshot.lastTick else {
            errorMessage = "Waiting for the live price…"
            return
        }

        let amount: OrderAmount
        do throws(TradeError) {
            amount = try OrderAmount(parsing: normalizedAmountText, unit: unit)
        } catch {
            errorMessage = error.message
            return
        }

        errorMessage = nil
        executingSide = side
        defer { executingSide = nil }

        do throws(OrderError) {
            lastTrade = try await portfolio.placeOrder(side: side, amount: amount, at: tick)
            amountText = ""
        } catch {
            errorMessage = error.message
        }
    }

    // MARK: - Private

    /// The keypad shows the region's decimal separator; the parser expects ".".
    private var normalizedAmountText: String {
        guard Locale.current.decimalSeparator == "," else { return amountText }
        return amountText.replacingOccurrences(of: ",", with: ".")
    }
}
