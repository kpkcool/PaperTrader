import Testing
@testable import Domain

@Suite("Money math")
struct MoneyTests {
    // MARK: FixedPointMath

    @Test("128-bit intermediate: a product above Int64.max still divides correctly")
    func noFalseOverflow() {
        // Int64.max × 2 does not fit in Int64, but (Int64.max × 2) ÷ 4 does.
        #expect(FixedPointMath.multiplyDivide(Int64.max, 2, by: 4, rounding: .down) == Int64.max / 2)
    }

    @Test("A result that does not fit in Int64 returns nil instead of crashing")
    func overflowReturnsNil() {
        #expect(FixedPointMath.multiplyDivide(Int64.max, Int64.max, by: 1, rounding: .down) == nil)
        #expect(FixedPointMath.multiplyDivide(Int64.max, 2, by: 1, rounding: .down) == nil)
    }

    @Test func roundsDownAndUp() {
        // 10 × 1 ÷ 3 = 3.33...
        #expect(FixedPointMath.multiplyDivide(10, 1, by: 3, rounding: .down) == 3)
        #expect(FixedPointMath.multiplyDivide(10, 1, by: 3, rounding: .up) == 4)
        // Exact division is not bumped up.
        #expect(FixedPointMath.multiplyDivide(9, 1, by: 3, rounding: .up) == 3)
    }

    @Test func rejectsNegativeInputsAndBadDivisor() {
        #expect(FixedPointMath.multiplyDivide(-1, 5, by: 1, rounding: .down) == nil)
        #expect(FixedPointMath.multiplyDivide(1, 5, by: 0, rounding: .down) == nil)
    }

    // MARK: Price conversions

    @Test func convertsBetweenUSDAndBTC() throws {
        let p = try price(cents: fiftyThousand)
        // $100 at $50,000 = 0.002 BTC
        #expect(p.bitcoinAmount(for: USDCents(10_000), rounding: .down) == Satoshis(200_000))
        // 0.002 BTC at $50,000 = $100
        #expect(p.usdValue(of: Satoshis(200_000), rounding: .down) == USDCents(10_000))
    }

    @Test func conversionRounding() throws {
        let p = try price(cents: thirtyThousand)
        // $100 at $30,000 = 333,333.33 sats
        #expect(p.bitcoinAmount(for: USDCents(10_000), rounding: .down) == Satoshis(333_333))
        #expect(p.bitcoinAmount(for: USDCents(10_000), rounding: .up) == Satoshis(333_334))
        // 333,333 sats at $30,000 = 9,999.99 cents
        #expect(p.usdValue(of: Satoshis(333_333), rounding: .down) == USDCents(9_999))
        #expect(p.usdValue(of: Satoshis(333_333), rounding: .up) == USDCents(10_000))
    }

    // MARK: Checked arithmetic

    @Test func checkedAdditionAndSubtraction() {
        #expect(USDCents(150).adding(USDCents(50)) == USDCents(200))
        #expect(USDCents(150).subtracting(USDCents(50)) == USDCents(100))
        #expect(USDCents(Int64.max).adding(USDCents(1)) == nil)
        #expect(Satoshis(Int64.min).subtracting(Satoshis(1)) == nil)
    }

    // MARK: Wallet & portfolio value

    @Test func startingWalletIsTenThousandDollarsAndZeroBTC() {
        #expect(Wallet.starting.usd == USDCents(1_000_000))
        #expect(Wallet.starting.btc == .zero)
    }

    @Test("Portfolio value = USD + BTC × live price")
    func totalValue() throws {
        let wallet = Wallet(usd: USDCents(500_000), btc: Satoshis(10_000_000))  // $5,000 + 0.1 BTC
        let atFifty = try price(cents: fiftyThousand)
        let atThirty = try price(cents: thirtyThousand)
        #expect(wallet.totalValue(at: atFifty) == USDCents(1_000_000))
        // Same wallet after the price moves to $30,000: $5,000 + $3,000
        #expect(wallet.totalValue(at: atThirty) == USDCents(800_000))
    }

    @Test("BTC part of the value is rounded down to whole cents")
    func totalValueRoundsDown() throws {
        // 1 sat at $30,000 is worth 0.03 cents -> 0
        let wallet = Wallet(usd: USDCents(100), btc: Satoshis(1))
        let p = try price(cents: thirtyThousand)
        #expect(wallet.totalValue(at: p) == USDCents(100))
    }

    @Test func totalValueOverflowReturnsNil() throws {
        let wallet = Wallet(usd: .zero, btc: Satoshis(Int64.max))
        let p = try price(cents: Int64.max)
        #expect(wallet.totalValue(at: p) == nil)
    }
}
