import Foundation

/// The result of a successful order: the wallet after the trade, and the ledger row to store.
public struct TradeExecution: Hashable, Sendable {
    public let wallet: Wallet
    public let trade: Trade
}

/// Executes market orders against a wallet. Pure logic: no network, no database, no clock.
///
/// The same inputs always give the same output, which makes every rule here unit-testable.
/// Serializing orders and saving the result atomically is the job of `TradingService` (UseCases).
public struct TradingEngine: Sendable {
    /// Smallest order allowed, measured on the USD side. Defaults to $1.00.
    public let minimumOrder: USDCents

    public init(minimumOrder: USDCents = USDCents(100)) {
        self.minimumOrder = minimumOrder
    }

    /// Executes a market order at `price`, the live price locked at the moment the user tapped.
    ///
    /// - Parameters:
    ///   - tradeID / executedAt: injected so tests get predictable values.
    /// - Throws: `TradeError` describing why the order was rejected. The wallet is never partially changed.
    public func execute(
        side: TradeSide,
        amount: OrderAmount,
        price: Price,
        wallet: Wallet,
        tradeID: UUID = UUID(),
        executedAt: Date = Date()
    ) throws(TradeError) -> TradeExecution {
        guard amount.isPositive else { throw .amountMustBePositive }

        let (btc, usd) = try legs(side: side, amount: amount, price: price)

        guard usd >= minimumOrder, btc.isPositive else {
            throw .belowMinimumOrder(minimum: minimumOrder)
        }

        let newWallet: Wallet
        switch side {
        case .buy:
            guard wallet.usd >= usd else {
                throw .insufficientUSD(available: wallet.usd, required: usd)
            }
            guard let newUSD = wallet.usd.subtracting(usd),
                  let newBTC = wallet.btc.adding(btc) else { throw .amountTooLarge }
            newWallet = Wallet(usd: newUSD, btc: newBTC)

        case .sell:
            guard wallet.btc >= btc else {
                throw .insufficientBTC(available: wallet.btc, required: btc)
            }
            guard let newBTC = wallet.btc.subtracting(btc),
                  let newUSD = wallet.usd.adding(usd) else { throw .amountTooLarge }
            newWallet = Wallet(usd: newUSD, btc: newBTC)
        }

        let trade = Trade(
            id: tradeID,
            side: side,
            btcAmount: btc,
            usdAmount: usd,
            price: price,
            executedAt: executedAt
        )
        return TradeExecution(wallet: newWallet, trade: trade)
    }

    /// Works out both sides of the order from the one the user entered.
    ///
    /// Rounding rule: what the user *receives* is rounded down, what the user *pays* is rounded up.
    /// So a trade can never create value out of rounding (buy-then-sell never ends above where it started).
    private func legs(
        side: TradeSide,
        amount: OrderAmount,
        price: Price
    ) throws(TradeError) -> (btc: Satoshis, usd: USDCents) {
        // Optional because a conversion returns nil if the result would not fit in Int64.
        let quotedBTC: Satoshis?
        let quotedUSD: USDCents?

        switch (side, amount) {
        case (.buy, .usd(let spend)):       // pay exactly `spend`, receive BTC
            quotedBTC = price.bitcoinAmount(for: spend, rounding: .down)
            quotedUSD = spend
        case (.buy, .btc(let receive)):     // receive exactly `receive`, pay USD
            quotedBTC = receive
            quotedUSD = price.usdValue(of: receive, rounding: .up)
        case (.sell, .btc(let give)):       // give exactly `give`, receive USD
            quotedBTC = give
            quotedUSD = price.usdValue(of: give, rounding: .down)
        case (.sell, .usd(let receive)):    // receive exactly `receive`, give BTC
            quotedBTC = price.bitcoinAmount(for: receive, rounding: .up)
            quotedUSD = receive
        }

        guard let btc = quotedBTC, let usd = quotedUSD else { throw .amountTooLarge }
        return (btc, usd)
    }
}
