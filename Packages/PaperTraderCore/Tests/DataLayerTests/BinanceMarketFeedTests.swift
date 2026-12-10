import Foundation
import os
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

    @Test("No network -> offline")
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

    @Test("Offline, then back online -> reconnects without waiting for backoff")
    func reconnectsWhenBackOnline() async {
        let (connectivity, network) = AsyncStream.makeStream(of: Bool.self)
        let feed = BinanceMarketFeed(
            rest: BinanceRESTClient { request in try httpResponse(200, for: request, body: restKlinesJSON) },
            makeSocket: { _ in FakeSocket(queue: MessageQueue([socketKlineJSON])) },
            connectivity: { connectivity }
        )

        let stream = await feed.updates()
        await feed.start()
        network.yield(false)
        var sawOffline = false
        var sawLive = false
        for await snapshot in stream {
            if snapshot.connection == .offline, !sawOffline {
                sawOffline = true
                network.yield(true)
            }
            if sawOffline, snapshot.connection == .live {
                sawLive = true
                break
            }
        }
        await feed.stop()

        #expect(sawOffline)
        #expect(sawLive)
    }

    @Test("Monitor stuck on offline: the background retry still recovers to live")
    func recoversEvenIfMonitorMissesReconnection() async {
        let feed = BinanceMarketFeed(
            rest: BinanceRESTClient { request in try httpResponse(200, for: request, body: restKlinesJSON) },
            makeSocket: { _ in FakeSocket(queue: MessageQueue([socketKlineJSON])) },
            connectivity: { AsyncStream { $0.yield(false) } }  // never reports online again
        )

        let stream = await feed.updates()
        await feed.start()
        var sawLive = false
        for await snapshot in stream where snapshot.connection == .live {
            sawLive = true
            break
        }
        await feed.stop()

        #expect(sawLive)
    }

    @Test("History that failed before connecting is reloaded once live messages arrive")
    func reloadsHistoryAfterFailedLoad() async {
        let calls = RequestLog()
        let feed = BinanceMarketFeed(
            rest: BinanceRESTClient { request in
                await calls.append(request.url?.host ?? "")
                // First load fails (still offline); later loads succeed.
                if await calls.hosts.count == 1 { throw URLError(.notConnectedToInternet) }
                return try httpResponse(200, for: request, body: restKlinesJSON)
            },
            makeSocket: { _ in FakeSocket(queue: MessageQueue([socketKlineJSON])) },
            connectivity: { AsyncStream { $0.yield(true) } }
        )

        let stream = await feed.updates()
        await feed.start()
        var recovered: MarketSnapshot?
        for await snapshot in stream where snapshot.connection == .live && snapshot.candles.count == 2 {
            recovered = snapshot
            break
        }
        await feed.stop()

        #expect(recovered?.historyError == nil)
    }

    @Test("A history reload that fails again is retried while live, until it succeeds")
    func keepsRetryingHistoryWhileLive() async {
        let calls = RequestLog()
        // A clock that moves 11 s on every reading, so each message is past the 10 s retry interval.
        let elapsed = OSAllocatedUnfairLock(initialState: 0.0)
        let feed = BinanceMarketFeed(
            rest: BinanceRESTClient { request in
                await calls.append(request.url?.host ?? "")
                // The load before connecting and the first retry both fail; the next one succeeds.
                if await calls.hosts.count <= 2 { throw URLError(.networkConnectionLost) }
                return try httpResponse(200, for: request, body: restKlinesJSON)
            },
            makeSocket: { _ in FakeSocket(queue: MessageQueue(Array(repeating: socketKlineJSON, count: 5))) },
            connectivity: { AsyncStream { $0.yield(true) } },
            now: {
                let seconds = elapsed.withLock { value -> Double in
                    value += 11
                    return value
                }
                return Date(timeIntervalSince1970: 1_765_000_000 + seconds)
            }
        )

        let stream = await feed.updates()
        await feed.start()
        var recovered: MarketSnapshot?
        for await snapshot in stream where snapshot.connection == .live && snapshot.historyError == nil
            && snapshot.candles.count == 2 {
            recovered = snapshot
            break
        }
        await feed.stop()

        #expect(recovered != nil)
    }
}
