import Domain
import Foundation

/// Saves the live price to disk now and then, so the portfolio can be valued if the app starts offline.
///
/// Ticks arrive about every 2 seconds; writing each one would be wasted disk work. Saving at most once
/// per `minimumInterval` keeps the cached price at most that old.
public actor LastPriceRecorder {
    private let repository: any PortfolioRepository
    private let minimumInterval: TimeInterval
    private var lastSavedAt: Date?

    public init(repository: any PortfolioRepository, minimumInterval: TimeInterval = 15) {
        self.repository = repository
        self.minimumInterval = minimumInterval
    }

    public func record(_ tick: PriceTick) async {
        if let lastSavedAt, tick.receivedAt.timeIntervalSince(lastSavedAt) < minimumInterval {
            return
        }
        // Set before the await, so a second tick arriving during the save is skipped (actor re-entrancy).
        lastSavedAt = tick.receivedAt
        // Best effort: if this write fails, the only effect is an older cached price for the offline view.
        try? await repository.saveLastKnownPrice(tick)
    }
}
