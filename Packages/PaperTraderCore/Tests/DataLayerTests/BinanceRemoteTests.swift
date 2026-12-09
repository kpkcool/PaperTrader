import Foundation
import Testing
@testable import DataLayer
import Domain

@Suite("Binance remote")
struct BinanceRemoteTests {
    // MARK: Config

    @Test func buildsURLs() {
        let config = BinanceConfig.default
        #expect(config.klinesURL(for: .primary)?.absoluteString
            == "https://api.binance.com/api/v3/klines?symbol=BTCUSDT&interval=1m&limit=200")
        #expect(config.socketURL(for: .primary)?.absoluteString
            == "wss://stream.binance.com:9443/ws/btcusdt@kline_1m")
        #expect(config.socketURL(for: .fallback)?.absoluteString
            == "wss://data-stream.binance.vision/ws/btcusdt@kline_1m")
    }

    // MARK: Decoding

    @Test("Decodes REST klines (arrays of mixed types) into candles in cents")
    func decodesRESTKlines() throws {
        let rows = try JSONDecoder().decode([KlineDTO].self, from: Data(restKlinesJSON.utf8))
        let candle = try rows[0].candle()

        #expect(rows.count == 2)
        #expect(candle.openTime == Date(timeIntervalSince1970: 1_765_000_000))
        #expect(candle.open.centsPerBitcoin == 9_700_000)
        #expect(candle.high.centsPerBitcoin == 9_725_050)
        #expect(candle.low.centsPerBitcoin == 9_690_010)
        #expect(candle.close.centsPerBitcoin == 9_712_345)
    }

    @Test func decodesSocketKline() throws {
        let candle = try KlineEventDTO.candle(from: socketKlineJSON)
        #expect(candle.openTime == Date(timeIntervalSince1970: 1_765_000_060))
        #expect(candle.close.centsPerBitcoin == 9_721_099)
    }

    @Test("Bad prices and other messages are invalidData", arguments: [
        #"{"result":null,"id":1}"#,
        #"{"e":"kline","k":{"t":1,"o":"abc","h":"1","l":"1","c":"1"}}"#,
        "not json",
    ])
    func rejectsInvalidSocketMessages(text: String) {
        #expect(throws: MarketDataError.invalidData) {
            try KlineEventDTO.candle(from: text)
        }
    }

    // MARK: REST client

    @Test("A region-blocked primary host falls back to binance.vision")
    func fallsBackWhenBlocked() async throws {
        let log = RequestLog()
        let client = BinanceRESTClient { request in
            let host = request.url?.host ?? ""
            await log.append(host)
            if host == "api.binance.com" {
                return try httpResponse(451, for: request)
            }
            return try httpResponse(200, for: request, body: restKlinesJSON)
        }

        let candles = try await client.fetchCandles()

        #expect(candles.count == 2)
        #expect(await log.hosts == ["api.binance.com", "data-api.binance.vision"])
    }

    @Test("Every host blocked -> regionBlocked")
    func allHostsBlocked() async {
        let client = BinanceRESTClient { request in try httpResponse(403, for: request) }
        await #expect(throws: MarketDataError.regionBlocked) {
            try await client.fetchCandles()
        }
    }

    @Test("Offline is reported as offline, without trying the fallback")
    func offline() async {
        let log = RequestLog()
        let client = BinanceRESTClient { request in
            await log.append(request.url?.host ?? "")
            throw URLError(.notConnectedToInternet)
        }
        await #expect(throws: MarketDataError.offline) {
            try await client.fetchCandles()
        }
        #expect(await log.hosts.count == 1)
    }

    @Test func otherStatusCodes() async {
        let client = BinanceRESTClient { request in try httpResponse(500, for: request) }
        await #expect(throws: MarketDataError.badResponse(statusCode: 500)) {
            try await client.fetchCandles()
        }
    }

    // MARK: Backoff

    @Test("Backoff doubles from 1s and caps at 30s")
    func backoffGrowth() {
        let backoff = ReconnectBackoff()
        let delays = (1...7).map { backoff.delay(forAttempt: $0, jitter: 1.0) }
        #expect(delays == [.seconds(1), .seconds(2), .seconds(4), .seconds(8), .seconds(16), .seconds(30), .seconds(30)])
        #expect(backoff.delay(forAttempt: 1_000, jitter: 1.0) == .seconds(30))
    }

    @Test("Jitter scales the delay between 50% and 100%")
    func backoffJitter() {
        let backoff = ReconnectBackoff()
        #expect(backoff.delay(forAttempt: 6, jitter: 0.5) == .seconds(15))
        #expect(backoff.delay(forAttempt: 6, jitter: 0.1) == .seconds(15))  // clamped to 0.5
        #expect(backoff.delay(forAttempt: 6, jitter: 7) == .seconds(30))     // clamped to 1.0
    }
}
