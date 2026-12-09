import Domain
import Foundation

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
    private let config: BinanceConfig
    private let rest: BinanceRESTClient
    private let makeSocket: WebSocketFactory
    private let connectivity: @Sendable () -> AsyncStream<Bool>
    private let backoff: ReconnectBackoff
    private let jitter: @Sendable () -> Double
    private let now: @Sendable () -> Date

    private var snapshot = MarketSnapshot()
    private var subscribers: [UUID: AsyncStream<MarketSnapshot>.Continuation] = [:]
    private var connectivityTask: Task<Void, Never>?
    private var connectionTask: Task<Void, Never>?

    public init(
        config: BinanceConfig = .default,
        rest: BinanceRESTClient? = nil,
        makeSocket: @escaping WebSocketFactory = { URLSessionWebSocket(url: $0) },
        connectivity: @escaping @Sendable () -> AsyncStream<Bool> = { NetworkConnectivity.updates() },
        backoff: ReconnectBackoff = ReconnectBackoff(),
        jitter: @escaping @Sendable () -> Double = { Double.random(in: 0.5...1.0) },
        now: @escaping @Sendable () -> Date = { Date() }
    ) {
        self.config = config
        self.rest = rest ?? BinanceRESTClient(config: config)
        self.makeSocket = makeSocket
        self.connectivity = connectivity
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
        // Connecting is driven by connectivity: the monitor reports the current state immediately,
        // so "online" starts the connection loop and "offline" stops it.
        connectivityTask = Task { [weak self, connectivity] in
            for await isOnline in connectivity() {
                await self?.connectivityChanged(isOnline: isOnline)
            }
        }
    }

    public func stop() {
        connectivityTask?.cancel()
        connectivityTask = nil
        connectionTask?.cancel()
        connectionTask = nil
        publish { $0.connection = .idle }
    }

    // MARK: - Connectivity

    private func connectivityChanged(isOnline: Bool) {
        if isOnline {
            guard connectionTask == nil else { return }
            connectionTask = Task { [weak self] in
                await self?.runConnectionLoop()
            }
        } else {
            connectionTask?.cancel()
            connectionTask = nil
            publish { $0.connection = .offline }
        }
    }

    // MARK: - Connection loop

    private struct ConnectionResult {
        var receivedMessages = false
        var error: MarketDataError?
    }

    /// Connects, streams until the connection ends, waits with backoff, and repeats until cancelled.
    private func runConnectionLoop() async {
        guard !config.endpoints.isEmpty else {
            publishFromConnection { $0.connection = .unavailable(.network) }
            return
        }

        var attempt = 0
        var endpointIndex = 0
        var blockedEndpoints = Set<Int>()

        while !Task.isCancelled {
            if attempt == 0 {
                publishFromConnection { $0.connection = .connecting }
            }

            // On first connect this loads the chart; on reconnects it fills candles missed while disconnected.
            await refreshHistory()
            guard !Task.isCancelled else { return }

            let result = await runConnection(to: config.endpoints[endpointIndex])
            guard !Task.isCancelled else { return }

            if result.receivedMessages {
                // The connection worked for a while: start counting retries from scratch.
                attempt = 0
                blockedEndpoints.removeAll()
            } else {
                // This host never delivered a message: try the next one.
                if result.error == .regionBlocked { blockedEndpoints.insert(endpointIndex) }
                endpointIndex = (endpointIndex + 1) % config.endpoints.count
            }

            attempt += 1
            let delay = backoff.delay(forAttempt: attempt, jitter: jitter())
            if blockedEndpoints.count == config.endpoints.count {
                publishFromConnection { $0.connection = .unavailable(.regionBlocked) }
            } else {
                publishFromConnection { $0.connection = .reconnecting(retryIn: delay) }
            }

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
            publishFromConnection {
                $0.candles = CandleSeries.merge($0.candles, with: history, limit: config.candleLimit)
                $0.historyError = nil
            }
        } catch {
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
            await self.consumeMessages(from: socket)
        } onCancel: {
            socket.cancel()
        }
        socket.cancel()
        return result
    }

    private func consumeMessages(from socket: any WebSocketConnection) async -> ConnectionResult {
        var result = ConnectionResult()
        do {
            while !Task.isCancelled {
                let text = try await Self.receive(from: socket, timeout: config.receiveTimeout)
                // Skip anything that is not a kline update rather than dropping a healthy connection.
                guard let candle = try? KlineEventDTO.candle(from: text) else { continue }

                let receivedAt = now()
                result.receivedMessages = true
                publishFromConnection {
                    $0.connection = .live
                    $0.candles = CandleSeries.merge($0.candles, with: [candle], limit: config.candleLimit)
                    // The close of the current candle is the latest traded price.
                    $0.lastTick = PriceTick(price: candle.close, receivedAt: receivedAt)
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
