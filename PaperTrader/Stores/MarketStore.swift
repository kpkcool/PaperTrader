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
    /// When the current connection attempt started (nil unless connecting or reconnecting).
    /// The banner's grace period is measured from here, not from when prices stopped: after time offline,
    /// a reconnect that takes a second must not flash a "Reconnecting" banner just because the outage was long.
    private(set) var connectingSince: Date?
    /// The banner to show, if any. Re-evaluated on every update and once a second (see `tickNotice`),
    /// because it depends on how long the connection attempt has been running.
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
        let next = ConnectionNotice(connection: snapshot.connection, connectingSince: connectingSince, now: .now)
        if next != notice { notice = next }
    }

    private static func isConnecting(_ connection: ConnectionStatus) -> Bool {
        switch connection {
        case .connecting, .reconnecting: true
        case .idle, .live, .offline, .unavailable: false
        }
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
            // Retries between attempts (reconnecting in 1 s, 2 s, …) are one attempt for this timer.
            if Self.isConnecting(next.connection) {
                if connectingSince == nil { connectingSince = .now }
            } else {
                connectingSince = nil
            }
            updateNotice()
            if let tick = next.lastTick {
                await priceRecorder.record(tick)  // throttled inside; cheap to call often
            }
        }
    }
}
