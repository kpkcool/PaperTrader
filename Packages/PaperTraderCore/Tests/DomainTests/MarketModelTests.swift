import Foundation
import Testing
@testable import Domain

@Suite("Candles and ticks")
struct MarketModelTests {
    private func candle(minute: Int, close: Int64) throws -> Candle {
        let p = try price(cents: close)
        return Candle(openTime: Date(timeIntervalSince1970: Double(minute * 60)), open: p, high: p, low: p, close: p)
    }

    @Test("Merge replaces candles with the same open time and keeps them sorted")
    func mergeReplacesAndSorts() throws {
        let existing = [try candle(minute: 1, close: 100), try candle(minute: 2, close: 200)]
        let incoming = [try candle(minute: 3, close: 300), try candle(minute: 2, close: 250)]

        let merged = CandleSeries.merge(existing, with: incoming, limit: 10)

        #expect(merged.map(\.close.centsPerBitcoin) == [100, 250, 300])
    }

    @Test("Merge fills a gap left while disconnected")
    func mergeFillsGap() throws {
        let beforeDisconnect = [try candle(minute: 1, close: 100), try candle(minute: 2, close: 200)]
        let refetched = try (2...5).map { try candle(minute: $0, close: Int64($0) * 100) }

        let merged = CandleSeries.merge(beforeDisconnect, with: refetched, limit: 10)

        #expect(merged.map { Int($0.openTime.timeIntervalSince1970) / 60 } == [1, 2, 3, 4, 5])
    }

    @Test("Merge keeps only the newest `limit` candles")
    func mergeTrimsToLimit() throws {
        let candles = try (1...5).map { try candle(minute: $0, close: 100) }
        let merged = CandleSeries.merge([], with: candles, limit: 3)
        #expect(merged.map { Int($0.openTime.timeIntervalSince1970) / 60 } == [3, 4, 5])
    }

    @Test func tickStaleness() throws {
        let tick = PriceTick(price: try price(cents: fiftyThousand), receivedAt: Date(timeIntervalSince1970: 1_000))
        #expect(!tick.isStale(at: Date(timeIntervalSince1970: 1_005), maxAge: 5))
        #expect(tick.isStale(at: Date(timeIntervalSince1970: 1_005.1), maxAge: 5))
    }
}
