//
//  MoneyFormat.swift
//  PaperTrader
//

import Domain
import Foundation

/// Turns integer minor units into display strings.
/// `Decimal` is used only here, for display, because it represents 0.01 exactly; balances themselves stay Int64.
enum MoneyFormat {
    /// Always shown as US dollars with a "$" sign, regardless of the device region.
    private static let usdStyle = Decimal.FormatStyle.Currency(code: "USD", locale: Locale(identifier: "en_US"))

    static func usd(_ amount: USDCents) -> String {
        (Decimal(amount.rawValue) / 100).formatted(usdStyle)
    }

    static func btc(_ amount: Satoshis) -> String {
        let bitcoin = Decimal(amount.rawValue) / Decimal(Satoshis.perBitcoin)
        return bitcoin.formatted(.number.precision(.fractionLength(8))) + " BTC"
    }
}
