//
//  CandlestickChart.swift
//  PaperTrader
//

import Charts
import Domain
import SwiftUI

/// A K-line chart drawn with Swift Charts: a thin `RuleMark` from low to high (the wick)
/// and a wider `RectangleMark` from open to close (the body). Green if the price closed up, red if down.
struct CandlestickChart: View {
    let candles: [Candle]

    /// How many of the most recent candles to show. 60 one-minute candles = the last hour,
    /// which keeps each body wide enough to read on a phone.
    var visibleCount = 60

    private var visible: [Candle] { Array(candles.suffix(visibleCount)) }

    var body: some View {
        Chart(visible) { candle in
            let color = candle.close >= candle.open ? Color.green : Color.red

            RuleMark(
                x: .value("Time", candle.openTime, unit: .minute),
                yStart: .value("Low", dollars(candle.low)),
                yEnd: .value("High", dollars(candle.high))
            )
            .lineStyle(StrokeStyle(lineWidth: 1))
            .foregroundStyle(color)

            RectangleMark(
                x: .value("Time", candle.openTime, unit: .minute),
                yStart: .value("Open", dollars(candle.open)),
                yEnd: .value("Close", bodyEnd(candle)),
                width: .ratio(0.7)
            )
            .foregroundStyle(color)
        }
        .chartYScale(domain: yDomain)
        .chartYAxis { AxisMarks(position: .trailing) }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Bitcoin price chart, last \(visible.count) minutes")
        .accessibilityValue(accessibilitySummary)
    }

    // MARK: - Helpers

    /// Charts plot `Double`, so prices are converted here, for drawing only. Money math never uses Double.
    private func dollars(_ price: Price) -> Double {
        Double(price.centsPerBitcoin) / 100
    }

    /// Zoom the y-axis to the visible prices; the default would start at $0 and flatten every candle.
    private var yDomain: ClosedRange<Double> {
        guard let low = visible.map(\.low).min(), let high = visible.map(\.high).max() else { return 0...1 }
        let padding = max((dollars(high) - dollars(low)) * 0.05, 1)
        return (dollars(low) - padding)...(dollars(high) + padding)
    }

    /// A candle that opened and closed at the same price would have a zero-height body and vanish,
    /// so give it a hairline height.
    private func bodyEnd(_ candle: Candle) -> Double {
        let open = dollars(candle.open)
        let close = dollars(candle.close)
        let minimumHeight = (yDomain.upperBound - yDomain.lowerBound) / 400
        return abs(close - open) < minimumHeight ? open + minimumHeight : close
    }

    private var accessibilitySummary: String {
        guard let first = visible.first, let last = visible.last,
              let low = visible.map(\.low).min(), let high = visible.map(\.high).max() else { return "No data" }
        return "From \(MoneyFormat.usd(first.open)) to \(MoneyFormat.usd(last.close)). "
            + "Low \(MoneyFormat.usd(low)), high \(MoneyFormat.usd(high))."
    }
}
