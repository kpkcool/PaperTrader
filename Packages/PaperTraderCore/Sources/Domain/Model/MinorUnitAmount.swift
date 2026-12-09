/// A money amount stored as a whole number of its smallest unit (cents, satoshis).
///
/// Balances are never stored as `Double`: binary floating point cannot represent
/// values like 0.1 exactly, so repeated trades would slowly drift. Integers are exact.
public protocol MinorUnitAmount: Hashable, Comparable, Sendable {
    /// How many decimal places one whole unit has (USD: 2, BTC: 8).
    static var decimalPlaces: Int { get }

    var rawValue: Int64 { get }
    init(_ rawValue: Int64)
}

extension MinorUnitAmount {
    public static var zero: Self { Self(0) }

    public var isPositive: Bool { rawValue > 0 }

    public static func < (lhs: Self, rhs: Self) -> Bool {
        lhs.rawValue < rhs.rawValue
    }

    /// Returns `nil` instead of crashing if the result does not fit in Int64.
    public func adding(_ other: Self) -> Self? {
        let (result, overflow) = rawValue.addingReportingOverflow(other.rawValue)
        return overflow ? nil : Self(result)
    }

    /// Returns `nil` instead of crashing if the result does not fit in Int64.
    public func subtracting(_ other: Self) -> Self? {
        let (result, overflow) = rawValue.subtractingReportingOverflow(other.rawValue)
        return overflow ? nil : Self(result)
    }
}
