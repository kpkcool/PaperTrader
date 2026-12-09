/// The price of 1 BTC in US cents. $97,123.45 == `centsPerBitcoin: 9_712_345`.
///
/// A price is always greater than zero, so it is always safe to divide by.
public struct Price: Hashable, Comparable, Sendable {
    public let centsPerBitcoin: Int64

    /// Returns `nil` for zero or negative prices.
    public init?(centsPerBitcoin: Int64) {
        guard centsPerBitcoin > 0 else { return nil }
        self.centsPerBitcoin = centsPerBitcoin
    }

    /// Parses a Binance price string such as `"97123.45000000"` straight into cents, never via `Double`.
    ///
    /// Binance pads BTCUSDT prices to 8 decimals, but their tick size is 0.01, so the extra digits are
    /// zeros. If a non-zero digit ever appears past the cents, it is dropped (rounded down).
    public init?(binanceString: String) {
        guard let cents = try? DecimalParser.minorUnits(
            from: binanceString,
            decimalPlaces: USDCents.decimalPlaces,
            extraDigits: .truncate
        ) else { return nil }
        self.init(centsPerBitcoin: cents)
    }

    public static func < (lhs: Price, rhs: Price) -> Bool {
        lhs.centsPerBitcoin < rhs.centsPerBitcoin
    }
}

// MARK: - Conversions

/// Which way to round when a conversion does not come out to a whole cent or satoshi.
public enum RoundingDirection: Sendable {
    case down
    case up
}

extension Price {
    /// USD value of a bitcoin amount: `satoshis × centsPerBitcoin ÷ 100,000,000`.
    /// Returns `nil` if the result does not fit in Int64 or the amount is negative.
    public func usdValue(of amount: Satoshis, rounding: RoundingDirection) -> USDCents? {
        FixedPointMath.multiplyDivide(
            amount.rawValue, centsPerBitcoin, by: Satoshis.perBitcoin, rounding: rounding
        ).map(USDCents.init)
    }

    /// How much bitcoin a dollar amount is worth: `cents × 100,000,000 ÷ centsPerBitcoin`.
    /// Returns `nil` if the result does not fit in Int64 or the amount is negative.
    public func bitcoinAmount(for amount: USDCents, rounding: RoundingDirection) -> Satoshis? {
        FixedPointMath.multiplyDivide(
            amount.rawValue, Satoshis.perBitcoin, by: centsPerBitcoin, rounding: rounding
        ).map(Satoshis.init)
    }
}
