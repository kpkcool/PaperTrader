import Domain
import Foundation

/// One row of `GET /api/v3/klines`. Binance sends each candle as a JSON array of mixed types:
/// `[openTime, "open", "high", "low", "close", "volume", closeTime, ...]`
/// so it is decoded by position with an unkeyed container.
struct KlineDTO: Decodable {
    let openTime: Int64
    let open: String
    let high: String
    let low: String
    let close: String

    init(from decoder: any Decoder) throws {
        var container = try decoder.unkeyedContainer()
        openTime = try container.decode(Int64.self)
        open = try container.decode(String.self)
        high = try container.decode(String.self)
        low = try container.decode(String.self)
        close = try container.decode(String.self)
        // The remaining fields (volume, close time, trade count, ...) are not used.
    }

    func candle() throws(MarketDataError) -> Candle {
        try makeCandle(openTimeMilliseconds: openTime, open: open, high: high, low: low, close: close)
    }
}

/// A message from the `<symbol>@kline_<interval>` WebSocket stream:
/// `{"e":"kline","E":1765000001000,"s":"BTCUSDT","k":{"t":1765000000000,"o":"97100.00","c":"97123.45",...}}`
struct KlineEventDTO: Decodable {
    let kline: Kline

    enum CodingKeys: String, CodingKey {
        case kline = "k"
    }

    struct Kline: Decodable {
        let openTime: Int64
        let open: String
        let high: String
        let low: String
        let close: String

        enum CodingKeys: String, CodingKey {
            case openTime = "t"
            case open = "o"
            case high = "h"
            case low = "l"
            case close = "c"
        }
    }

    /// Decodes one text frame into a candle. Throws `invalidData` for anything else.
    static func candle(from text: String) throws(MarketDataError) -> Candle {
        let event: KlineEventDTO
        do {
            event = try JSONDecoder().decode(KlineEventDTO.self, from: Data(text.utf8))
        } catch {
            throw .invalidData
        }
        let k = event.kline
        return try makeCandle(openTimeMilliseconds: k.openTime, open: k.open, high: k.high, low: k.low, close: k.close)
    }
}

/// Shared mapping from Binance strings to a `Candle`. Prices are parsed straight into cents (no Double).
func makeCandle(
    openTimeMilliseconds: Int64,
    open: String,
    high: String,
    low: String,
    close: String
) throws(MarketDataError) -> Candle {
    guard let open = Price(binanceString: open),
          let high = Price(binanceString: high),
          let low = Price(binanceString: low),
          let close = Price(binanceString: close) else {
        throw .invalidData
    }
    // Double is fine for a timestamp: milliseconds since 1970 fit exactly in a Double's 53-bit mantissa.
    let openTime = Date(timeIntervalSince1970: Double(openTimeMilliseconds) / 1000)
    return Candle(openTime: openTime, open: open, high: high, low: low, close: close)
}

extension MarketDataError {
    /// Maps URLSession errors to the cases the UI cares about.
    init(_ error: URLError) {
        switch error.code {
        case .notConnectedToInternet, .networkConnectionLost, .dataNotAllowed, .internationalRoamingOff:
            self = .offline
        case .timedOut:
            self = .timedOut
        default:
            self = .network
        }
    }
}
