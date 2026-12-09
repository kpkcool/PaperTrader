import Foundation

/// One K-line (candlestick): open, high, low and close prices for one interval.
public struct Candle: Hashable, Sendable, Identifiable {
    /// Start of the interval. Unique per candle, so it is also the id used to merge updates.
    public let openTime: Date
    public let open: Price
    public let high: Price
    public let low: Price
    public let close: Price

    public var id: Date { openTime }

    public init(openTime: Date, open: Price, high: Price, low: Price, close: Price) {
        self.openTime = openTime
        self.open = open
        self.high = high
        self.low = low
        self.close = close
    }
}

/// Merging candles from REST history and the live stream.
public enum CandleSeries {
    /// Merges `incoming` into `existing` by `openTime`. Incoming wins, because it is newer data
    /// (the live stream keeps updating the current candle). Result is sorted oldest first and
    /// trimmed to the newest `limit` candles, so memory stays bounded however long the app runs.
    public static func merge(_ existing: [Candle], with incoming: [Candle], limit: Int) -> [Candle] {
        var byOpenTime: [Date: Candle] = [:]
        for candle in existing { byOpenTime[candle.openTime] = candle }
        for candle in incoming { byOpenTime[candle.openTime] = candle }
        let sorted = byOpenTime.values.sorted { $0.openTime < $1.openTime }
        return Array(sorted.suffix(max(limit, 0)))
    }
}
