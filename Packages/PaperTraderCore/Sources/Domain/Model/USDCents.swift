/// US dollars as whole cents. $10,000.00 == `USDCents(1_000_000)`.
///
/// A separate type from `Satoshis` so the compiler stops us mixing up dollars and bitcoin.
public struct USDCents: MinorUnitAmount {
    public static let decimalPlaces = 2

    public let rawValue: Int64

    public init(_ rawValue: Int64) {
        self.rawValue = rawValue
    }
}
