//
//  PortfolioViewModel.swift
//  PaperTrader
//

import Domain
import Foundation
import Observation

/// Maps the portfolio and the live price to what the Portfolio screen shows.
@Observable
final class PortfolioViewModel {
    let market: MarketStore
    let portfolio: PortfolioStore

    init(market: MarketStore, portfolio: PortfolioStore) {
        self.market = market
        self.portfolio = portfolio
    }

    /// The price used to value BTC: the live tick, or the last price saved to disk when offline.
    var valuationTick: PriceTick? {
        market.snapshot.lastTick ?? portfolio.portfolio?.lastKnownPrice
    }

    var isLivePrice: Bool { market.snapshot.lastTick != nil }

    var wallet: Wallet? { portfolio.portfolio?.wallet }

    /// USD balance + BTC balance × price.
    var totalValue: USDCents? {
        guard let wallet, let price = valuationTick?.price else { return nil }
        return wallet.totalValue(at: price)
    }

    /// Value of the BTC balance alone.
    var bitcoinValue: USDCents? {
        guard let wallet, let price = valuationTick?.price else { return nil }
        return price.usdValue(of: wallet.btc, rounding: .down)
    }

    /// Gain or loss against the $10,000 every account starts with.
    var profitAndLoss: USDCents? {
        totalValue?.subtracting(Wallet.starting.usd)
    }
}
