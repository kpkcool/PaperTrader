//
//  ErrorMessages.swift
//  PaperTrader
//

import Domain
import UseCases

/// User-facing text for Core errors. Kept in the app so Core stays free of UI copy.
extension TradeError {
    var message: String {
        switch self {
        case .invalidAmount:
            "Enter a valid number."
        case .amountMustBePositive:
            "Enter an amount greater than zero."
        case .tooManyDecimalPlaces(let max):
            max == 2 ? "USD amounts can have at most 2 decimal places." : "BTC amounts can have at most \(max) decimal places."
        case .belowMinimumOrder(let minimum):
            "The minimum order is \(MoneyFormat.usd(minimum))."
        case .insufficientUSD(let available, _):
            "Not enough USD. You have \(MoneyFormat.usd(available))."
        case .insufficientBTC(let available, _):
            "Not enough BTC. You have \(MoneyFormat.btc(available))."
        case .amountTooLarge:
            "That amount is too large."
        }
    }
}

extension OrderError {
    var message: String {
        switch self {
        case .rejected(let error):
            error.message
        case .stalePrice:
            "The live price is out of date. Wait for a fresh price and try again."
        case .orderInProgress:
            "Another order is still being processed."
        case .portfolioNotLoaded:
            "Your portfolio is still loading."
        case .saveFailed:
            "The trade couldn't be saved, so it was not executed. Please try again."
        }
    }
}

extension ConnectionStatus {
    /// Short status line shown under the live price.
    var label: String {
        switch self {
        case .idle: "Paused"
        case .connecting: "Connecting…"
        case .live: "Live"
        case .reconnecting(let retryIn):
            "Reconnecting in \(Self.wholeSeconds(retryIn))s…"
        case .offline: "Offline"
        case .unavailable(.regionBlocked): "Market data unavailable in your region"
        case .unavailable: "Market data unavailable"
        }
    }

    /// A delay rounded up to whole seconds, at least 1, for display.
    private static func wholeSeconds(_ duration: Duration) -> Int64 {
        let (seconds, attoseconds) = duration.components
        return max(1, seconds + (attoseconds > 0 ? 1 : 0))
    }
}
