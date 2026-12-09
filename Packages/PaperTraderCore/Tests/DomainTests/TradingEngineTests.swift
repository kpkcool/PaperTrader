import Foundation
import Testing
@testable import Domain

@Suite("TradingEngine")
struct TradingEngineTests {
    let engine = TradingEngine()
    let fixedID = UUID()
    let fixedDate = Date(timeIntervalSince1970: 1_765_000_000)

    // MARK: Buy / sell math

    @Test("Buy $100 at $50,000 -> 0.002 BTC, and the trade records the locked price")
    func buyWithUSD() throws {
        let p = try price(cents: fiftyThousand)
        let result = try engine.execute(
            side: .buy, amount: .usd(USDCents(10_000)), price: p,
            wallet: .starting, tradeID: fixedID, executedAt: fixedDate
        )

        #expect(result.wallet == Wallet(usd: USDCents(990_000), btc: Satoshis(200_000)))
        #expect(result.trade == Trade(
            id: fixedID, side: .buy, btcAmount: Satoshis(200_000), usdAmount: USDCents(10_000),
            price: p, executedAt: fixedDate
        ))
    }

    @Test("Sell 0.002 BTC at $50,000 -> $100")
    func sellWithBTC() throws {
        let wallet = Wallet(usd: USDCents(990_000), btc: Satoshis(200_000))
        let result = try engine.execute(
            side: .sell, amount: .btc(Satoshis(200_000)), price: price(cents: fiftyThousand), wallet: wallet
        )

        #expect(result.wallet == Wallet(usd: USDCents(1_000_000), btc: .zero))
        #expect(result.trade.side == .sell)
        #expect(result.trade.usdAmount == USDCents(10_000))
    }

    @Test("Max buy spends all USD; max sell sells all BTC")
    func maxBuyAndSell() throws {
        let p = try price(cents: fiftyThousand)
        let afterBuy = try engine.execute(
            side: .buy, amount: .usd(Wallet.starting.usd), price: p, wallet: .starting
        ).wallet
        #expect(afterBuy == Wallet(usd: .zero, btc: Satoshis(20_000_000)))  // 0.2 BTC

        let afterSell = try engine.execute(
            side: .sell, amount: .btc(afterBuy.btc), price: p, wallet: afterBuy
        ).wallet
        #expect(afterSell == .starting)
    }

    // MARK: Rounding (user receives: down, user pays: up)

    @Test("Buying with USD rounds the BTC received down")
    func buyUSDRoundsDown() throws {
        let result = try engine.execute(
            side: .buy, amount: .usd(USDCents(10_000)), price: price(cents: thirtyThousand), wallet: .starting
        )
        // $100 / $30,000 = 333,333.33 sats -> 333,333
        #expect(result.trade.btcAmount == Satoshis(333_333))
        #expect(result.trade.usdAmount == USDCents(10_000))
    }

    @Test("Buying a BTC amount rounds the USD paid up")
    func buyBTCRoundsCostUp() throws {
        let result = try engine.execute(
            side: .buy, amount: .btc(Satoshis(333_334)), price: price(cents: thirtyThousand), wallet: .starting
        )
        // 333,334 sats × $30,000 = 10,000.02 cents -> pays 10,001
        #expect(result.trade.usdAmount == USDCents(10_001))
    }

    @Test("Selling BTC rounds the USD received down")
    func sellBTCRoundsDown() throws {
        let wallet = Wallet(usd: .zero, btc: Satoshis(333_333))
        let result = try engine.execute(
            side: .sell, amount: .btc(Satoshis(333_333)), price: price(cents: thirtyThousand), wallet: wallet
        )
        // 333,333 sats × $30,000 = 9,999.99 cents -> 9,999
        #expect(result.wallet == Wallet(usd: USDCents(9_999), btc: .zero))
    }

    @Test("Selling for a USD amount rounds the BTC given up")
    func sellUSDRoundsBTCUp() throws {
        let wallet = Wallet(usd: .zero, btc: Satoshis(Satoshis.perBitcoin))
        let result = try engine.execute(
            side: .sell, amount: .usd(USDCents(10_000)), price: price(cents: thirtyThousand), wallet: wallet
        )
        #expect(result.trade.btcAmount == Satoshis(333_334))
        #expect(result.wallet.usd == USDCents(10_000))
    }

    @Test("Buy-all then sell-all at the same price never ends above the start")
    func roundTripNeverCreatesMoney() throws {
        let p = try price(cents: thirtyThousand)
        let afterBuy = try engine.execute(
            side: .buy, amount: .usd(Wallet.starting.usd), price: p, wallet: .starting
        ).wallet
        let afterSell = try engine.execute(
            side: .sell, amount: .btc(afterBuy.btc), price: p, wallet: afterBuy
        ).wallet

        #expect(afterBuy.btc == Satoshis(33_333_333))
        #expect(afterSell.usd == USDCents(999_999))
        #expect(afterSell.usd <= Wallet.starting.usd)
    }

    // MARK: Validation

    @Test("Zero or negative amounts are rejected", arguments: [
        OrderAmount.usd(.zero), .btc(.zero), .usd(USDCents(-500)), .btc(Satoshis(-1)),
    ])
    func rejectsNonPositiveAmounts(amount: OrderAmount) throws {
        let p = try price(cents: fiftyThousand)
        for side in TradeSide.allCases {
            #expect(throws: TradeError.amountMustBePositive) {
                try engine.execute(side: side, amount: amount, price: p, wallet: .starting)
            }
        }
    }

    @Test("Not enough USD to buy")
    func insufficientUSD() throws {
        let p = try price(cents: fiftyThousand)
        #expect(throws: TradeError.insufficientUSD(available: USDCents(1_000_000), required: USDCents(1_000_001))) {
            try engine.execute(side: .buy, amount: .usd(USDCents(1_000_001)), price: p, wallet: .starting)
        }
        // 1 BTC at $50,000 costs more than $10,000.
        #expect(throws: TradeError.insufficientUSD(available: USDCents(1_000_000), required: USDCents(5_000_000))) {
            try engine.execute(side: .buy, amount: .btc(Satoshis(Satoshis.perBitcoin)), price: p, wallet: .starting)
        }
    }

    @Test("Not enough BTC to sell")
    func insufficientBTC() throws {
        let p = try price(cents: fiftyThousand)
        #expect(throws: TradeError.insufficientBTC(available: .zero, required: Satoshis(100_000))) {
            try engine.execute(side: .sell, amount: .btc(Satoshis(100_000)), price: p, wallet: .starting)
        }
    }

    @Test("Orders below $1.00 are rejected; exactly $1.00 is allowed")
    func minimumOrder() throws {
        let p = try price(cents: fiftyThousand)
        #expect(throws: TradeError.belowMinimumOrder(minimum: USDCents(100))) {
            try engine.execute(side: .buy, amount: .usd(USDCents(99)), price: p, wallet: .starting)
        }
        // 1 sat at $50,000 is worth 0.05 cents.
        let wallet = Wallet(usd: .zero, btc: Satoshis(1))
        #expect(throws: TradeError.belowMinimumOrder(minimum: USDCents(100))) {
            try engine.execute(side: .sell, amount: .btc(Satoshis(1)), price: p, wallet: wallet)
        }

        let result = try engine.execute(side: .buy, amount: .usd(USDCents(100)), price: p, wallet: .starting)
        #expect(result.trade.btcAmount == Satoshis(2_000))
    }

    @Test("An order whose BTC side rounds to 0 sats is rejected")
    func btcSideRoundsToZero() throws {
        let absurdPrice = try price(cents: 20_000_000_000)  // $200,000,000 per BTC
        #expect(throws: TradeError.belowMinimumOrder(minimum: USDCents(100))) {
            try engine.execute(side: .buy, amount: .usd(USDCents(100)), price: absurdPrice, wallet: .starting)
        }
    }

    // MARK: Overflow

    @Test("A conversion too large for Int64 throws instead of crashing")
    func conversionOverflow() throws {
        let p = try price(cents: Int64.max)
        #expect(throws: TradeError.amountTooLarge) {
            try engine.execute(side: .buy, amount: .btc(Satoshis(Int64.max)), price: p, wallet: .starting)
        }
    }

    @Test("Crediting a wallet past Int64.max throws instead of crashing")
    func walletCreditOverflow() throws {
        let wallet = Wallet(usd: USDCents(1_000_000), btc: Satoshis(Int64.max))
        let p = try price(cents: fiftyThousand)
        #expect(throws: TradeError.amountTooLarge) {
            try engine.execute(side: .buy, amount: .usd(USDCents(10_000)), price: p, wallet: wallet)
        }
    }
}
