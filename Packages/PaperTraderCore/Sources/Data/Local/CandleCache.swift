import Domain
import Foundation

/// Keeps the last candle history on disk, so the chart can be shown immediately on launch,
/// including when the app starts offline, like production trading apps do.
///
/// A small JSON file in Caches: it is disposable market data (the system may delete it, and it is
/// reloaded from Binance anyway), so it lives apart from the wallet database. Failures are ignored:
/// without a cache the app simply loads the chart from the network.
public struct CandleCache: Sendable {
    private let fileURL: URL?

    public init(fileURL: URL?) {
        self.fileURL = fileURL
    }

    /// `Caches/PaperTrader/<symbol>-<interval>-candles.json`.
    public static func standard(symbol: String = BinanceConfig.default.symbol,
                                interval: String = BinanceConfig.default.interval) -> CandleCache {
        let directory = URL.cachesDirectory.appending(path: "PaperTrader")
        return CandleCache(fileURL: directory.appending(path: "\(symbol)-\(interval)-candles.json"))
    }

    /// No caching. The default for tests and previews.
    public static let disabled = CandleCache(fileURL: nil)

    /// Prices are stored as integer cents, the same as in memory: nothing goes through Double.
    private struct Stored: Codable {
        var savedAt: Date
        /// One row per candle: [openTime (ms), open, high, low, close] in cents.
        var rows: [[Int64]]
    }

    public func load() -> (candles: [Candle], savedAt: Date)? {
        guard let fileURL, let data = try? Data(contentsOf: fileURL),
              let stored = try? JSONDecoder().decode(Stored.self, from: data) else { return nil }
        let candles = stored.rows.compactMap(Self.candle(from:))
        return candles.isEmpty ? nil : (candles, stored.savedAt)
    }

    public func save(_ candles: [Candle], at date: Date) {
        guard let fileURL, !candles.isEmpty else { return }
        let rows = candles.map { candle in
            [
                Int64((candle.openTime.timeIntervalSince1970 * 1000).rounded()),
                candle.open.centsPerBitcoin, candle.high.centsPerBitcoin,
                candle.low.centsPerBitcoin, candle.close.centsPerBitcoin,
            ]
        }
        guard let data = try? JSONEncoder().encode(Stored(savedAt: date, rows: rows)) else { return }
        try? FileManager.default.createDirectory(
            at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true
        )
        try? data.write(to: fileURL, options: .atomic)
    }

    private static func candle(from row: [Int64]) -> Candle? {
        guard row.count == 5,
              let open = Price(centsPerBitcoin: row[1]), let high = Price(centsPerBitcoin: row[2]),
              let low = Price(centsPerBitcoin: row[3]), let close = Price(centsPerBitcoin: row[4]) else { return nil }
        return Candle(
            openTime: Date(timeIntervalSince1970: Double(row[0]) / 1000),
            open: open, high: high, low: low, close: close
        )
    }
}
