//
//  MarketStore.swift
//  PaperTrader
//

import Domain
import Foundation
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
    /// When prices stopped being live (nil while live). Starts "now", since the app launches not yet live.
    private(set) var notLiveSince: Date? = .now
    /// The banner to show, if any. Re-evaluated on every update and once a second (see `tickNotice`),
    /// because it depends on how long prices have not been live.
    private(set) var notice: ConnectionNotice?

    @ObservationIgnored private let market: any MarketRepository
    @ObservationIgnored private let priceRecorder: LastPriceRecorder

    init(market: any MarketRepository, priceRecorder: LastPriceRecorder) {
        self.market = market
        self.priceRecorder = priceRecorder
    }

    /// Re-evaluates the banner once a second, for as long as the calling task lives.
    func tickNotice() async {
        while !Task.isCancelled {
            updateNotice()
            try? await Task.sleep(for: .seconds(1))
        }
    }

    private func updateNotice() {
        let next = ConnectionNotice(connection: snapshot.connection, notLiveSince: notLiveSince, now: .now)
        if next != notice { notice = next }
    }

    /// Reconnects now and reloads the chart (Retry buttons).
    func retry() async {
        await market.retry()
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
            if next.connection == .live {
                notLiveSince = nil
            } else if notLiveSince == nil {
                notLiveSince = .now
            }
            updateNotice()
            if let tick = next.lastTick {
                await priceRecorder.record(tick)  // throttled inside; cheap to call often
            }
        }
    }
}
