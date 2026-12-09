/// Why market data could not be loaded or streamed.
public enum MarketDataError: Error, Hashable, Sendable {
    /// The device has no internet connection.
    case offline
    /// Any other network failure (DNS, TLS, connection refused, ...).
    case network
    /// No response or no message within the time limit (e.g. a silently dead socket).
    case timedOut
    /// Binance refused this region or network (HTTP 451 or 403) on every host we tried.
    case regionBlocked
    case badResponse(statusCode: Int)
    /// The response was not in the expected format.
    case invalidData
}

/// State of the live price connection, for the connection banner.
public enum ConnectionStatus: Hashable, Sendable {
    /// Not started, or stopped because the app is in the background.
    case idle
    case connecting
    /// Receiving live prices.
    case live
    /// The connection dropped; the next attempt starts after `retryIn`.
    case reconnecting(retryIn: Duration)
    /// The device has no network path. Reconnects as soon as it has one.
    case offline
    /// Every host failed with this error (e.g. region blocked). Still retrying in the background.
    case unavailable(MarketDataError)
}

/// Everything the UI needs to draw the market: chart, live price and connection state.
public struct MarketSnapshot: Hashable, Sendable {
    /// Oldest first, at most `BinanceConfig.candleLimit` candles.
    public var candles: [Candle]
    /// Latest live price from the WebSocket. Trades execute at this price; REST history never sets it.
    public var lastTick: PriceTick?
    public var connection: ConnectionStatus
    /// Set when the last REST history load failed (chart error state); cleared on the next success.
    public var historyError: MarketDataError?

    public init(
        candles: [Candle] = [],
        lastTick: PriceTick? = nil,
        connection: ConnectionStatus = .idle,
        historyError: MarketDataError? = nil
    ) {
        self.candles = candles
        self.lastTick = lastTick
        self.connection = connection
        self.historyError = historyError
    }
}
