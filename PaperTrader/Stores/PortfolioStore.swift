//
//  PortfolioStore.swift
//  PaperTrader
//

import Domain
import Observation
import UseCases

/// The user's portfolio as the UI sees it. All changes go through `TradingService`.
@Observable
final class PortfolioStore {
    /// nil until the first load finishes.
    private(set) var portfolio: PortfolioSnapshot?
    private(set) var loadFailed = false

    @ObservationIgnored private let service: TradingService

    init(service: TradingService) {
        self.service = service
    }

    func load() async {
        do {
            portfolio = try await service.loadPortfolio()
            loadFailed = false
        } catch {
            loadFailed = true
        }
    }

    /// Places a market order at `tick`, the price locked when the user tapped.
    func placeOrder(side: TradeSide, amount: OrderAmount, at tick: PriceTick) async throws(OrderError) -> Trade {
        let confirmation = try await service.placeOrder(side: side, amount: amount, at: tick)
        portfolio = confirmation.portfolio
        return confirmation.trade
    }

    func resetAccount() async throws(OrderError) {
        portfolio = try await service.resetAccount()
    }
}
