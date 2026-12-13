import Testing
@testable import Domain

@Suite("DecimalParser")
struct DecimalParserTests {
    @Test("Parses Binance price strings into cents", arguments: [
        ("97123.45000000", Int64(9_712_345)),
        ("97123", 9_712_300),
        ("0.01", 1),
        ("100000.00000000", 10_000_000),
    ])
    func parsesBinancePrices(text: String, expectedCents: Int64) throws {
        let cents = try DecimalParser.minorUnits(from: text, decimalPlaces: 2, extraDigits: .truncate)
        #expect(cents == expectedCents)
    }

    @Test("Truncate mode drops digits past the cents (rounds down)")
    func truncatesExtraDigits() throws {
        let cents = try DecimalParser.minorUnits(from: "97123.459", decimalPlaces: 2, extraDigits: .truncate)
        #expect(cents == 9_712_345)
    }

    @Test("Accepts partial input users type mid-entry, and surrounding spaces")
    func acceptsPartialInput() throws {
        #expect(try DecimalParser.minorUnits(from: "5.", decimalPlaces: 2, extraDigits: .reject) == 500)
        #expect(try DecimalParser.minorUnits(from: ".5", decimalPlaces: 2, extraDigits: .reject) == 50)
        #expect(try DecimalParser.minorUnits(from: " 12.5 ", decimalPlaces: 2, extraDigits: .reject) == 1250)
    }

    @Test("Rejects anything that is not a plain decimal number",
          arguments: ["", " ", ".", "abc", "1.2.3", "-5", "+5", "1e5", "1,000.00", "12.3x", "1.23x", "٣"])
    func rejectsInvalidFormat(text: String) {
        #expect(throws: DecimalParser.Failure.invalidFormat) {
            try DecimalParser.minorUnits(from: text, decimalPlaces: 2, extraDigits: .reject)
        }
    }

    @Test("Reject mode refuses more decimals than allowed")
    func rejectsTooManyDecimals() {
        #expect(throws: DecimalParser.Failure.tooManyDecimalPlaces(max: 2)) {
            try DecimalParser.minorUnits(from: "10.123", decimalPlaces: 2, extraDigits: .reject)
        }
        #expect(throws: DecimalParser.Failure.tooManyDecimalPlaces(max: 8)) {
            try DecimalParser.minorUnits(from: "0.000000001", decimalPlaces: 8, extraDigits: .reject)
        }
    }

    @Test("Reject mode allows trailing zeros past the limit")
    func allowsTrailingZeros() throws {
        #expect(try DecimalParser.minorUnits(from: "10.120", decimalPlaces: 2, extraDigits: .reject) == 1012)
    }

    @Test("Largest value that fits in Int64 parses; one more overflows")
    func overflow() throws {
        // Int64.max == 9_223_372_036_854_775_807 cents
        #expect(try DecimalParser.minorUnits(
            from: "92233720368547758.07", decimalPlaces: 2, extraDigits: .reject
        ) == Int64.max)
        #expect(throws: DecimalParser.Failure.overflow) {
            try DecimalParser.minorUnits(from: "92233720368547758.08", decimalPlaces: 2, extraDigits: .reject)
        }
    }
}

@Suite("Price parsing")
struct PriceParsingTests {
    @Test func parsesBinanceString() {
        #expect(Price(binanceString: "97123.45000000")?.centsPerBitcoin == 9_712_345)
    }

    @Test("Zero, negative and garbage prices are rejected", arguments: ["0.00000000", "0", "-1.00", "", "NaN"])
    func rejectsInvalidPrices(text: String) {
        #expect(Price(binanceString: text) == nil)
    }

    @Test func rejectsNonPositiveCents() {
        #expect(Price(centsPerBitcoin: 0) == nil)
        #expect(Price(centsPerBitcoin: -1) == nil)
    }
}

@Suite("OrderAmount parsing")
struct OrderAmountParsingTests {
    @Test func parsesUSD() throws {
        #expect(try OrderAmount(parsing: "100.50", unit: .usd) == .usd(USDCents(10_050)))
    }

    @Test func parsesBTCToTheSatoshi() throws {
        #expect(try OrderAmount(parsing: "0.12345678", unit: .btc) == .btc(Satoshis(12_345_678)))
        #expect(try OrderAmount(parsing: "0.00000001", unit: .btc) == .btc(Satoshis(1)))
    }

    @Test("USD allows 2 decimals, BTC allows 8")
    func decimalPrecisionLimits() {
        #expect(throws: TradeError.tooManyDecimalPlaces(max: 2)) {
            try OrderAmount(parsing: "1.234", unit: .usd)
        }
        #expect(throws: TradeError.tooManyDecimalPlaces(max: 8)) {
            try OrderAmount(parsing: "0.123456789", unit: .btc)
        }
    }

    @Test func mapsParserErrorsToTradeErrors() {
        #expect(throws: TradeError.invalidAmount) {
            try OrderAmount(parsing: "abc", unit: .btc)
        }
        #expect(throws: TradeError.amountTooLarge) {
            try OrderAmount(parsing: "99999999999999999999", unit: .usd)
        }
    }
}
