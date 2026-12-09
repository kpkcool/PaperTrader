/// Every reason an order can be rejected. Typed, so the UI can show a precise message for each.
public enum TradeError: Error, Hashable, Sendable {
    /// The text is not a plain number (letters, two dots, minus sign, ...).
    case invalidAmount
    /// Zero or negative.
    case amountMustBePositive
    /// More decimals than the currency has (USD: 2, BTC: 8).
    case tooManyDecimalPlaces(max: Int)
    /// The USD side of the order is below the minimum (or the BTC side rounds to 0 sats).
    case belowMinimumOrder(minimum: USDCents)
    case insufficientUSD(available: USDCents, required: USDCents)
    case insufficientBTC(available: Satoshis, required: Satoshis)
    /// A number too large to represent safely. Reported instead of crashing.
    case amountTooLarge
}

extension TradeError {
    init(_ failure: DecimalParser.Failure) {
        switch failure {
        case .invalidFormat: self = .invalidAmount
        case .tooManyDecimalPlaces(let max): self = .tooManyDecimalPlaces(max: max)
        case .overflow: self = .amountTooLarge
        }
    }
}
