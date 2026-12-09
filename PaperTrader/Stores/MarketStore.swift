//
//  MarketStore.swift
//  PaperTrader
//

import Domain
import Observation
import UseCases

enum PriceDirection {
    case up
    case down
    case unchanged
}

/// The live market state shared by every screen (Trade and Portfolio both need the live price).
///
/// It subscribes once to `MarketRepository.updates()`, so all screens see the same snapshot.
@Observable
final class MarketStore {
    private(set) var snapshot = MarketSnapshot()
    /// Direction of the latest tick compared with the one before: drives the green/red price color.
    private(set) var priceDirection: PriceDirection = .unchanged

    @ObservationIgnored private let market: any MarketRepository
    @ObservationIgnored private let priceRecorder: LastPriceRecorder

    init(market: any MarketRepository, priceRecorder: LastPriceRecorder) {
        self.market = market
        self.priceRecorder = priceRecorder
    }

    /// Consumes market updates for as long as the calling task lives (it is run from a view's `.task`,
    /// which cancels it automatically).
    func observe() async {
        for await next in await market.updates() {
            if let newTick = next.lastTick, newTick != snapshot.lastTick, let oldPrice = snapshot.lastTick?.price {
                if newTick.price > oldPrice {
                    priceDirection = .up
                } else if newTick.price < oldPrice {
                    priceDirection = .down
                }
                // Same price: keep the previous color rather than flickering to neutral.
            }
            snapshot = next
            if let tick = next.lastTick {
                await priceRecorder.record(tick)  // throttled inside; cheap to call often
            }
        }
    }
}
