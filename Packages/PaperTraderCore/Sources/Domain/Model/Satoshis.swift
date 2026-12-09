/// Bitcoin as whole satoshis. 1 BTC == `Satoshis(100_000_000)`.
public struct Satoshis: MinorUnitAmount {
    public static let decimalPlaces = 8
    public static let perBitcoin: Int64 = 100_000_000

    public let rawValue: Int64

    public init(_ rawValue: Int64) {
        self.rawValue = rawValue
    }
}
