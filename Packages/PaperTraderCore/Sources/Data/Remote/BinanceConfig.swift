import Foundation

/// One Binance host pair: where to fetch REST history and where to open the WebSocket.
public struct BinanceEndpoint: Hashable, Sendable {
    public let restHost: String
    public let socketHost: String
    public let socketPort: Int?

    public init(restHost: String, socketHost: String, socketPort: Int?) {
        self.restHost = restHost
        self.socketHost = socketHost
        self.socketPort = socketPort
    }

    /// Main Binance API.
    public static let primary = BinanceEndpoint(
        restHost: "api.binance.com", socketHost: "stream.binance.com", socketPort: 9443
    )

    /// Binance's public market-data-only mirror. It serves the same klines and streams and is
    /// reachable from some regions/networks where api.binance.com answers HTTP 451 or 403.
    public static let fallback = BinanceEndpoint(
        restHost: "data-api.binance.vision", socketHost: "data-stream.binance.vision", socketPort: nil
    )
}

/// All Binance settings in one place. No API key is needed for public market data.
public struct BinanceConfig: Sendable {
    /// Tried in order. If one fails, the next is used.
    public var endpoints: [BinanceEndpoint]
    /// Binance trades BTC against USDT; the UI always shows it as USD.
    public var symbol: String
    public var interval: String
    /// Candles fetched on launch and kept in memory.
    public var candleLimit: Int
    /// Binance sends a kline update about every 2 seconds. If nothing arrives for this long,
    /// the socket is treated as silently dead and reconnected.
    public var receiveTimeout: Duration

    public init(
        endpoints: [BinanceEndpoint] = [.primary, .fallback],
        symbol: String = "BTCUSDT",
        interval: String = "1m",
        candleLimit: Int = 200,
        receiveTimeout: Duration = .seconds(10)
    ) {
        self.endpoints = endpoints
        self.symbol = symbol
        self.interval = interval
        self.candleLimit = candleLimit
        self.receiveTimeout = receiveTimeout
    }

    public static let `default` = BinanceConfig()

    /// `https://<host>/api/v3/klines?symbol=BTCUSDT&interval=1m&limit=200`
    public func klinesURL(for endpoint: BinanceEndpoint) -> URL? {
        var components = URLComponents()
        components.scheme = "https"
        components.host = endpoint.restHost
        components.path = "/api/v3/klines"
        components.queryItems = [
            URLQueryItem(name: "symbol", value: symbol),
            URLQueryItem(name: "interval", value: interval),
            URLQueryItem(name: "limit", value: String(candleLimit)),
        ]
        return components.url
    }

    /// `wss://<host>[:port]/ws/btcusdt@kline_1m` (stream names are lowercase).
    public func socketURL(for endpoint: BinanceEndpoint) -> URL? {
        let port = endpoint.socketPort.map { ":\($0)" } ?? ""
        return URL(string: "wss://\(endpoint.socketHost)\(port)/ws/\(symbol.lowercased())@kline_\(interval)")
    }
}
