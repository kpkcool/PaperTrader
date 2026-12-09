//
//  AppContainer.swift
//  PaperTrader
//

import DataLayer
import Domain
import UseCases

/// Builds the app's objects once, at launch, and hands them to the screens (manual dependency injection).
///
/// Screens depend on protocols (`MarketRepository`, `PortfolioRepository`) and on use cases, never on
/// Binance or SwiftData directly, so previews and tests can pass in fakes. No DI framework is needed
/// for an object graph this small.
@MainActor
final class AppContainer {
    let market: any MarketRepository
    let tradingService: TradingService
    let priceRecorder: LastPriceRecorder
    /// Shared UI state: one live market subscription and one portfolio for every screen.
    let marketStore: MarketStore
    let portfolioStore: PortfolioStore
    /// Set if the on-device database could not be opened. The app then runs on an in-memory store,
    /// so it stays usable, and the UI can warn that trades will not be saved.
    let storageError: (any Error)?

    init(market: any MarketRepository, portfolio: any PortfolioRepository, storageError: (any Error)? = nil) {
        // Built as locals first: a class cannot read its own properties until all of them are set.
        let tradingService = TradingService(repository: portfolio)
        let priceRecorder = LastPriceRecorder(repository: portfolio)
        self.market = market
        self.tradingService = tradingService
        self.priceRecorder = priceRecorder
        self.marketStore = MarketStore(market: market, priceRecorder: priceRecorder)
        self.portfolioStore = PortfolioStore(service: tradingService)
        self.storageError = storageError
    }

    /// The real app: live Binance data and the SwiftData store on disk.
    static func live() -> AppContainer {
        let portfolio: any PortfolioRepository
        var storageError: (any Error)?
        do {
            portfolio = try PortfolioStorage.makeRepository()
        } catch {
            storageError = error
            portfolio = InMemoryPortfolioRepository()
        }
        return AppContainer(market: BinanceMarketFeed(), portfolio: portfolio, storageError: storageError)
    }

    /// For SwiftUI previews: nothing is written to disk.
    static func preview() -> AppContainer {
        AppContainer(market: BinanceMarketFeed(), portfolio: InMemoryPortfolioRepository())
    }
}
