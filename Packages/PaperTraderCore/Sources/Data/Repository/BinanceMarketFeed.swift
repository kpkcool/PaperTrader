import Domain
import Foundation
import OSLog

/// `MarketRepository` backed by Binance: REST history + live WebSocket, with recovery.
///
/// What it handles, so the UI does not have to:
/// - No network → `.offline`, then reconnects the moment `NWPathMonitor` reports a path again.
/// - Socket drops or goes silent (no message within `receiveTimeout`) → reconnect with backoff + jitter.
/// - Host blocked (HTTP 451/403) or failing → switch to the fallback host.
/// - Before every (re)connect → refetch candles over REST and merge by open time, filling any gap.
///
/// It is an actor, so the snapshot and subscriber list are only touched by one task at a time.
public actor BinanceMarketFeed: MarketRepository {
    /// Our own readable log lines. In Xcode's console, filter by `subsystem:com.kpkcool.PaperTrader`
    /// to hide the networking stack's verbose output for failed requests.
    private static let log = Logger(subsystem: "com.kpkcool.PaperTrader", category: "MarketFeed")

    /// While offline, one lightweight attempt this often, instead of the normal backoff: each failed
    /// request is cheap but makes the system log a long error, and the network monitor reconnects us
    /// immediately anyway when it sees the network come back.
    private static let offlineProbeInterval: Duration = .seconds(10)

    private let config: BinanceConfig
    private let rest: BinanceRESTClient
    private let makeSocket: WebSocketFactory
    private let connectivity: @Sendable () -> AsyncStream<Bool>
    private let cache: CandleCache
    private let backoff: ReconnectBackoff
    private let jitter: @Sendable () -> Double
    private let now: @Sendable () -> Date

    private var snapshot = MarketSnapshot()
    private var subscribers: [UUID: AsyncStream<MarketSnapshot>.Continuation] = [:]
    private var connectivityTask: Task<Void, Never>?
    private var connectionTask: Task<Void, Never>?
    /// Whether the device is online: nil until known, set by the network monitor, and set to true
    /// whenever a message actually arrives (the monitor can be wrong, notably in the Simulator).
    private var isOnline: Bool?

    public init(
        config: BinanceConfig = .default,
        rest: BinanceRESTClient? = nil,
        makeSocket: @escaping WebSocketFactory = { URLSessionWebSocket(url: $0) },
        connectivity: @escaping @Sendable () -> AsyncStream<Bool> = { NetworkConnectivity.updates() },
        cache: CandleCache = .disabled,
        backoff: ReconnectBackoff = ReconnectBackoff(),
        jitter: @escaping @Sendable () -> Double = { Double.random(in: 0.5...1.0) },
        now: @escaping @Sendable () -> Date = { Date() }
    ) {
        self.config = config
        self.rest = rest ?? BinanceRESTClient(config: config)
        self.makeSocket = makeSocket
        self.connectivity = connectivity
        self.cache = cache
        self.backoff = backoff
        self.jitter = jitter
        self.now = now
    }

    // MARK: - MarketRepository

    public func updates() -> AsyncStream<MarketSnapshot> {
        let id = UUID()
        // The UI only ever needs the latest snapshot, so a slow subscriber skips stale ones.
        let (stream, continuation) = AsyncStream.makeStream(
            of: MarketSnapshot.self, bufferingPolicy: .bufferingNewest(1)
        )
        continuation.onTermination = { [weak self] _ in
            Task { await self?.removeSubscriber(id) }
        }
        subscribers[id] = continuation
        continuation.yield(snapshot)
        return stream
    }

    public func start() {
        guard connectivityTask == nil else { return }
        Self.log.info("Started")
        // Show the last saved chart straight away (it is marked with its age until fresh data arrives).
        if snapshot.candles.isEmpty, let cached = cache.load() {
            publish {
                $0.candles = Array(cached.candles.suffix(config.candleLimit))
                $0.historyUpdatedAt = cached.savedAt
            }
        }
        // Connecting is driven by connectivity: the monitor reports the current state immediately,
        // so "online" starts the connection loop and "offline" stops it.
        connectivityTask = Task { [weak self, connectivity] in
            for await isOnline in connectivity() {
                await self?.connectivityChanged(isOnline: isOnline)
            }
        }
    }

    public func stop() {
        // Going to the background: keep the latest chart, including candles streamed since the last load.
        // Stamp it with when the data is from, not when we went to the background: after an offline launch
        // the candles are still the old cached ones, and must not be labelled "updated just now" next time.
        cache.save(snapshot.candles, at: snapshot.lastTick?.receivedAt ?? snapshot.historyUpdatedAt ?? now())
        Self.log.info("Stopped (app in background)")
        connectivityTask?.cancel()
        connectivityTask = nil
        connectionTask?.cancel()
        connectionTask = nil
        isOnline = nil
        publish { $0.connection = .idle }
    }

    public func retry() {
        // Stopped (app in background): there is nothing to retry until `start()`.
        guard connectivityTask != nil else { return }
        Self.log.info("Retry requested")
        startConnectionLoop(recovering: true)
    }

    // MARK: - Connectivity

    private func connectivityChanged(isOnline nowOnline: Bool) {
        let wasOnline = isOnline
        isOnline = nowOnline
        if nowOnline, wasOnline != true {
            Self.log.info("Network available: connecting")
        } else if !nowOnline, wasOnline != false {
            Self.log.info("Network unavailable: offline, probing every 10s")
        }
        if nowOnline {
            // First report, or back online: connect right away rather than waiting out a backoff delay.
            // The monitor can repeat "online"; a connection that is already running is left alone.
            if wasOnline != true || connectionTask == nil {
                startConnectionLoop(recovering: wasOnline == false)
            }
        } else if wasOnline != false {
            // Only on the change to offline: the monitor reports "offline" once per interface going down,
            // and restarting each time would fire extra probes.
            publish { $0.connection = .offline }
            // Keep probing in the background instead of waiting only for the monitor: it can miss the
            // network coming back, so a successful attempt is also proof we're online.
            startConnectionLoop(recovering: false)
        }
    }

    /// Starts a fresh connection loop (attempt 0, history reload), replacing any running one.
    /// - Parameter recovering: true after an outage, so the banner reads "Reconnecting…" instead of
    ///   disappearing during the first attempt and flashing back if it fails.
    private func startConnectionLoop(recovering: Bool) {
        connectionTask?.cancel()
        connectionTask = Task { [weak self] in
            await self?.runConnectionLoop(recovering: recovering)
        }
    }

    /// Status while an attempt is starting.
    private func connectingStatus(recovering: Bool) -> ConnectionStatus {
        if isOnline == false { return .offline }
        return recovering ? .reconnecting(retryIn: .zero) : .connecting
    }

    // MARK: - Connection loop

    private struct ConnectionResult {
        var receivedMessages = false
        var error: MarketDataError?
    }

    /// Connects, streams until the connection ends, waits with backoff, and repeats until cancelled.
    private func runConnectionLoop(recovering: Bool) async {
        guard !config.endpoints.isEmpty else {
            publishFromConnection { $0.connection = .unavailable(.network) }
            return
        }

        var attempt = 0
        var endpointIndex = 0
        var blockedEndpoints = Set<Int>()

        while !Task.isCancelled {
            if attempt == 0 {
                let status = connectingStatus(recovering: recovering)
                publishFromConnection { $0.connection = status }
            }

            if isOnline == false {
                // Offline: skip the history request (it would only fail) and just probe the socket.
                // Mark the history as stale so it is reloaded as soon as live messages arrive.
                publishFromConnection { if $0.historyError == nil { $0.historyError = .offline } }
            } else {
                // On first connect this loads the chart; on reconnects it fills candles missed while
                // disconnected.
                await refreshHistory()
            }
            guard !Task.isCancelled else { return }

            let result = await runConnection(to: config.endpoints[endpointIndex])
            guard !Task.isCancelled else { return }

            if result.receivedMessages {
                // The connection worked for a while: start counting retries from scratch.
                attempt = 0
                blockedEndpoints.removeAll()
            } else if result.error != .offline {
                // This host never delivered a message: try the next one. Not when the device is offline:
                // that says nothing about the host, and the fallback is for blocked regions, not bad Wi-Fi.
                if result.error == .regionBlocked { blockedEndpoints.insert(endpointIndex) }
                endpointIndex = (endpointIndex + 1) % config.endpoints.count
            }

            attempt += 1
            let delay = isOnline == false
                ? Self.offlineProbeInterval
                : backoff.delay(forAttempt: attempt, jitter: jitter())
            if isOnline != false {
                let reason = result.error.map { "\($0)" } ?? "closed"
                let seconds = String(format: "%.1f", Double(delay.components.seconds) + Double(delay.components.attoseconds) / 1e18)
                Self.log.info("Connection ended (\(reason, privacy: .public)): retrying in \(seconds, privacy: .public)s (attempt \(attempt))")
            }
            let status: ConnectionStatus
            if isOnline == false {
                status = .offline  // still retrying quietly in the background
            } else if blockedEndpoints.count == config.endpoints.count {
                status = .unavailable(.regionBlocked)
            } else {
                status = .reconnecting(retryIn: delay)
            }
            publishFromConnection { $0.connection = status }

            do {
                try await Task.sleep(for: delay)
            } catch {
                return  // cancelled: going offline or to the background
            }
        }
    }

    private func refreshHistory() async {
        do throws(MarketDataError) {
            let history = try await rest.fetchCandles()
            let loadedAt = now()
            publishFromConnection {
                var candles = CandleSeries.merge($0.candles, with: history, limit: config.candleLimit)
                // While streaming, the socket's version of the current minute is newer than the REST response
                // (which may be a second or two old), so keep it: the last candle must never step back.
                if let tick = $0.lastTick, !tick.isStale(at: loadedAt, maxAge: Self.liveCandleMaxAge),
                   let live = $0.candles.last {
                    candles = CandleSeries.merge(candles, with: [live], limit: config.candleLimit)
                }
                $0.candles = candles
                $0.historyError = nil
                $0.historyUpdatedAt = loadedAt
            }
            Self.log.info("Loaded \(history.count) candles")
            cache.save(snapshot.candles, at: loadedAt)
        } catch {
            Self.log.info("History load failed (\(String(describing: error), privacy: .public))")
            publishFromConnection { $0.historyError = error }
        }
    }

    private func runConnection(to endpoint: BinanceEndpoint) async -> ConnectionResult {
        guard let url = config.socketURL(for: endpoint) else {
            return ConnectionResult(error: .invalidData)
        }
        let socket = makeSocket(url)
        // If this task is cancelled while waiting for a message, closing the socket makes receive() return.
        let result = await withTaskCancellationHandler {
            await self.consumeMessages(from: socket, url: url)
        } onCancel: {
            socket.cancel()
        }
        socket.cancel()
        return result
    }

    /// While live, how often to retry a history load that failed.
    private static let historyRetryInterval: TimeInterval = 10
    /// A streamed candle this fresh is newer than any REST history loaded at the same time.
    private static let liveCandleMaxAge: TimeInterval = 5

    private func consumeMessages(from socket: any WebSocketConnection, url: URL) async -> ConnectionResult {
        var result = ConnectionResult()
        var lastHistoryRetry: Date?
        do {
            while !Task.isCancelled {
                let text = try await Self.receive(from: socket, timeout: config.receiveTimeout)
                // Skip anything that is not a kline update rather than dropping a healthy connection.
                guard let candle = try? KlineEventDTO.candle(from: text) else { continue }

                let receivedAt = now()
                if !result.receivedMessages {
                    Self.log.info("Live via \(url.host() ?? "?", privacy: .public)")
                }
                result.receivedMessages = true
                isOnline = true  // a message arrived, so we are online whatever the monitor last said
                publishFromConnection {
                    $0.connection = .live
                    $0.candles = CandleSeries.merge($0.candles, with: [candle], limit: config.candleLimit)
                    // The close of the current candle is the latest traded price.
                    $0.lastTick = PriceTick(price: candle.close, receivedAt: receivedAt)
                }
                // The history load before this connection may have failed (e.g. right after the network came
                // back, a request can still fail on a stale connection). Live messages prove the network works,
                // so retry it now and every few seconds until it succeeds; otherwise the chart keeps a gap
                // for the time we were disconnected.
                let retryIsDue = lastHistoryRetry.map {
                    receivedAt.timeIntervalSince($0) >= Self.historyRetryInterval
                } ?? true
                if snapshot.historyError != nil, retryIsDue {
                    lastHistoryRetry = receivedAt
                    await refreshHistory()
                }
            }
        } catch {
            result.error = Self.classify(error, socket: socket)
        }
        return result
    }

    /// Waits for the next message, or fails with `.timedOut` after `timeout`.
    /// A socket can die without closing (e.g. switching networks); this is how that is detected.
    private static func receive(
        from socket: any WebSocketConnection,
        timeout: Duration
    ) async throws -> String {
        try await withThrowingTaskGroup(of: String.self) { group in
            group.addTask {
                try await socket.receive()
            }
            group.addTask {
                try await Task.sleep(for: timeout)
                socket.cancel()  // unblocks the receive() above so the group can finish
                throw MarketDataError.timedOut
            }
            defer { group.cancelAll() }
            guard let message = try await group.next() else { throw MarketDataError.network }
            return message
        }
    }

    private static func classify(_ error: any Error, socket: any WebSocketConnection) -> MarketDataError {
        if let status = socket.handshakeStatusCode, status == 451 || status == 403 {
            return .regionBlocked
        }
        if let error = error as? MarketDataError { return error }
        if let error = error as? URLError { return MarketDataError(error) }
        return .network
    }

    // MARK: - Publishing

    private func removeSubscriber(_ id: UUID) {
        subscribers[id] = nil
    }

    private func publish(_ change: (inout MarketSnapshot) -> Void) {
        change(&snapshot)
        for continuation in subscribers.values {
            continuation.yield(snapshot)
        }
    }

    /// For updates from the connection loop. A cancelled loop (going offline/background) may still be
    /// unwinding for a moment; its late updates are ignored so they cannot overwrite `.offline` or `.idle`.
    private func publishFromConnection(_ change: (inout MarketSnapshot) -> Void) {
        guard !Task.isCancelled else { return }
        publish(change)
    }
}
