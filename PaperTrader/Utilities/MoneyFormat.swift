//
//  MoneyFormat.swift
//  PaperTrader
//

import Domain
import Foundation

/// Turns integer minor units into display strings.
/// `Decimal` is used only here, for display, because it represents 0.01 exactly; balances themselves stay Int64.
///
/// `nonisolated`: the app target defaults to `@MainActor`, but these are pure functions with no shared
/// mutable state, so they are safe to call from anywhere (e.g. from error-message extensions on Core types).
nonisolated enum MoneyFormat {
    /// Always shown as US dollars with a "$" sign, regardless of the device region.
    private static let usdStyle = Decimal.FormatStyle.Currency(code: "USD", locale: Locale(identifier: "en_US"))

    /// "$10,000.00"
    static func usd(_ amount: USDCents) -> String {
        (Decimal(amount.rawValue) / 100).formatted(usdStyle)
    }

    /// The price of 1 BTC, e.g. "$97,123.45".
    static func usd(_ price: Price) -> String {
        usd(USDCents(price.centsPerBitcoin))
    }

    /// Whole dollars, e.g. "$48,255": for the chart's price tag, which sits beside whole-dollar axis labels.
    /// Display only; the exact price is shown in the header.
    static func usdWholeDollars(_ price: Price) -> String {
        (Decimal(price.centsPerBitcoin) / 100).formatted(usdStyle.precision(.fractionLength(0)))
    }

    /// "+$12.34" / "-$12.34": for profit and loss.
    static func signedUSD(_ amount: USDCents) -> String {
        amount.rawValue >= 0 ? "+" + usd(amount) : usd(amount)
    }

    /// "0.00200000 BTC"
    static func btc(_ amount: Satoshis) -> String {
        let bitcoin = Decimal(amount.rawValue) / Decimal(Satoshis.perBitcoin)
        return bitcoin.formatted(.number.precision(.fractionLength(8))) + " BTC"
    }

    /// "+1.25%": `part` as a share of `whole`.
    static func signedPercent(_ part: USDCents, of whole: USDCents) -> String {
        guard whole.rawValue != 0 else { return "–" }
        // Below 0.005% the value rounds to 0.00%; show that without a sign rather than "-0.00%".
        let (scaled, overflow) = part.rawValue.magnitude.multipliedReportingOverflow(by: 20_000)
        if !overflow, scaled < whole.rawValue.magnitude { return "0.00%" }
        let share = Decimal(part.rawValue) / Decimal(whole.rawValue)
        let text = share.formatted(.percent.precision(.fractionLength(2)))
        return part.rawValue >= 0 ? "+" + text : text
    }

    /// Plain number for an input field, e.g. "9900.5" or "0.002": no currency sign, no grouping,
    /// "." as decimal separator, trailing zeros trimmed. This is exactly what `OrderAmount(parsing:)` accepts.
    static func plain<Amount: MinorUnitAmount>(_ amount: Amount) -> String {
        var divisor: UInt64 = 1
        for _ in 0..<Amount.decimalPlaces { divisor *= 10 }

        let magnitude = amount.rawValue.magnitude
        let whole = magnitude / divisor
        var fraction = String(magnitude % divisor)
        fraction = String(repeating: "0", count: Amount.decimalPlaces - fraction.count) + fraction
        while fraction.last == "0" { fraction.removeLast() }

        let sign = amount.rawValue < 0 ? "-" : ""
        return fraction.isEmpty ? "\(sign)\(whole)" : "\(sign)\(whole).\(fraction)"
    }
}
