//
//  ErrorMessages.swift
//  PaperTrader
//

import Domain
import UseCases

/// User-facing text for Core errors. Kept in the app so Core stays free of UI copy.
/// The text itself is in Localizable.xcstrings, reached through `L10n`.
extension TradeError {
    var message: String {
        switch self {
        case .invalidAmount:
            L10n.Error.invalidNumber
        case .amountMustBePositive:
            L10n.Error.amountNotPositive
        case .tooManyDecimalPlaces(let max):
            max == 2 ? L10n.Error.usdDecimalPlaces : L10n.Error.btcDecimalPlaces(max)
        case .belowMinimumOrder(let minimum):
            L10n.Error.minimumOrder(MoneyFormat.usd(minimum))
        case .insufficientUSD(let available, _):
            L10n.Error.notEnoughUSD(MoneyFormat.usd(available))
        case .insufficientBTC(let available, _):
            L10n.Error.notEnoughBTC(MoneyFormat.btc(available))
        case .amountTooLarge:
            L10n.Error.amountTooLarge
        }
    }
}

extension OrderError {
    var message: String {
        switch self {
        case .rejected(let error):
            error.message
        case .stalePrice:
            L10n.Error.stalePrice
        case .orderInProgress:
            L10n.Error.orderInProgress
        case .portfolioNotLoaded:
            L10n.Error.portfolioLoading
        case .saveFailed:
            L10n.Error.saveFailed
        }
    }
}

extension ConnectionStatus {
    /// Short status line shown under the live price.
    var label: String {
        switch self {
        // Idle is only visible for a moment at launch, before the feed starts (in the background the app
        // is not on screen), so it reads as the start of connecting rather than "paused".
        case .idle: L10n.Connection.connecting
        case .connecting: L10n.Connection.connecting
        case .live: L10n.Connection.live
        // No countdown: with jitter it jumps around and reads as noise. A spinner shows it's working.
        case .reconnecting:
            L10n.Connection.reconnecting
        case .offline: L10n.Connection.offline
        case .unavailable(.regionBlocked): L10n.Connection.unavailableInRegion
        case .unavailable: L10n.Connection.unavailable
        }
    }
}
