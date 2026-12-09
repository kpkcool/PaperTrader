/// The user's two balances. Immutable: a trade produces a new `Wallet` rather than mutating one.
public struct Wallet: Hashable, Sendable {
    public let usd: USDCents
    public let btc: Satoshis

    public init(usd: USDCents, btc: Satoshis) {
        self.usd = usd
        self.btc = btc
    }

    /// Every new (or reset) account starts with $10,000.00 and 0 BTC.
    public static let starting = Wallet(usd: USDCents(1_000_000), btc: .zero)

    /// Portfolio value in USD: `usd + btc × price`. The BTC part is rounded down to a whole cent.
    /// Returns `nil` only if the value does not fit in Int64.
    public func totalValue(at price: Price) -> USDCents? {
        guard let btcValue = price.usdValue(of: btc, rounding: .down) else { return nil }
        return usd.adding(btcValue)
    }
}
