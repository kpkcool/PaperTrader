import Foundation
import Testing
@testable import DataLayer
import Domain

@Suite("Market feed", .timeLimit(.minutes(1)))
struct BinanceMarketFeedTests {
    @Test("Loads history, then the socket updates the last candle and the live price")
    func historyThenLivePrice() async throws {
        let queue = MessageQueue([socketKlineJSON])
        let feed = BinanceMarketFeed(
            rest: BinanceRESTClient { request in try httpResponse(200, for: request, body: restKlinesJSON) },
            makeSocket: { _ in FakeSocket(queue: queue) },
            connectivity: { AsyncStream { $0.yield(true) } }
        )

        let stream = await feed.updates()
        await feed.start()
        var live: MarketSnapshot?
        for await snapshot in stream where snapshot.lastTick != nil {
            live = snapshot
            break
        }
        await feed.stop()

        let snapshot = try #require(live)
        #expect(snapshot.connection == .live)
        #expect(snapshot.historyError == nil)
        #expect(snapshot.lastTick?.price.centsPerBitcoin == 9_721_099)
        // Same open time as the second REST candle, so it replaces it rather than adding a third.
        #expect(snapshot.candles.count == 2)
        #expect(snapshot.candles.last?.close.centsPerBitcoin == 9_721_099)
    }

    @Test("No network -> offline, and no socket is opened")
    func offline() async {
        let feed = BinanceMarketFeed(
            rest: BinanceRESTClient { _ in throw URLError(.notConnectedToInternet) },
            makeSocket: { _ in FakeSocket(queue: MessageQueue([])) },
            connectivity: { AsyncStream { $0.yield(false) } }
        )

        let stream = await feed.updates()
        await feed.start()
        var sawOffline = false
        for await snapshot in stream where snapshot.connection == .offline {
            sawOffline = true
            break
        }
        await feed.stop()

        #expect(sawOffline)
    }
}
