import Foundation
import Testing
@testable import DataLayer
import Domain

@Suite("Candle cache")
struct CandleCacheTests {
    private func temporaryCache() -> (CandleCache, URL) {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        return (CandleCache(fileURL: directory.appendingPathComponent("candles.json")), directory)
    }

    private func candles() throws -> [Candle] {
        try JSONDecoder().decode([KlineDTO].self, from: Data(restKlinesJSON.utf8)).map { try $0.candle() }
    }

    @Test("Saved candles load back exactly, in cents")
    func roundTrip() throws {
        let (cache, directory) = temporaryCache()
        defer { try? FileManager.default.removeItem(at: directory) }
        let original = try candles()
        let savedAt = Date(timeIntervalSince1970: 1_765_000_100)

        cache.save(original, at: savedAt)
        let loaded = try #require(cache.load())

        #expect(loaded.candles == original)
        #expect(loaded.savedAt == savedAt)
    }

    @Test("Missing file or disabled cache loads nothing")
    func emptyCases() {
        let (cache, _) = temporaryCache()
        #expect(cache.load() == nil)
        #expect(CandleCache.disabled.load() == nil)
    }

    @Test("Starting offline shows the cached chart with its age, before any network")
    func feedRestoresCachedChartOffline() async throws {
        let (cache, directory) = temporaryCache()
        defer { try? FileManager.default.removeItem(at: directory) }
        let savedAt = Date(timeIntervalSince1970: 1_765_000_100)
        cache.save(try candles(), at: savedAt)

        let feed = BinanceMarketFeed(
            rest: BinanceRESTClient { _ in throw URLError(.notConnectedToInternet) },
            makeSocket: { _ in FakeSocket(queue: MessageQueue([])) },
            connectivity: { AsyncStream { $0.yield(false) } },
            cache: cache
        )
        let stream = await feed.updates()
        await feed.start()
        var restored: MarketSnapshot?
        for await snapshot in stream where snapshot.connection == .offline {
            restored = snapshot
            break
        }
        await feed.stop()

        #expect(restored?.candles.count == 2)
        #expect(restored?.historyUpdatedAt == savedAt)
    }
}
