//
//  CandlestickChart.swift
//  PaperTrader
//

import Charts
import Domain
import SwiftUI

/// A K-line chart drawn with Swift Charts: a thin `RuleMark` from low to high (the wick)
/// and a wider `RectangleMark` from open to close (the body). Green if the price closed up, red if down.
/// A dashed line marks the live price.
struct CandlestickChart: View {
    /// 60 one-minute candles = the last hour, which keeps each body wide enough to read on a phone.
    static let visibleCount = 60

    let candles: [Candle]
    var livePrice: Price?

    private var visible: [Candle] { Array(candles.suffix(Self.visibleCount)) }

    var body: some View {
        Chart {
            ForEach(visible) { candle in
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

            if let livePrice {
                RuleMark(y: .value("Live price", dollars(livePrice)))
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 3]))
                    .foregroundStyle(Color.gray)
                    .annotation(position: .top, alignment: .leading, spacing: 2) {
                        Text(MoneyFormat.usd(livePrice))
                            .font(.caption2.weight(.semibold).monospacedDigit())
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Color(.tertiarySystemFill), in: Capsule())
                    }
            }
        }
        .chartYScale(domain: yDomain)
        .chartXAxis {
            // Time only ("12:15"), every 15 minutes: the full date did not fit and was cut off.
            AxisMarks(values: .stride(by: .minute, count: 15)) { _ in
                AxisGridLine()
                AxisValueLabel(format: .dateTime.hour().minute())
            }
        }
        .chartYAxis {
            AxisMarks(position: .trailing) { _ in
                AxisGridLine()
                // "$51,000": the axis is in US dollars like the rest of the UI.
                AxisValueLabel(format: FloatingPointFormatStyle<Double>.Currency(code: "USD", locale: Locale(identifier: "en_US"))
                    .precision(.fractionLength(0)))
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Bitcoin price chart, last \(visible.count) minutes")
        .accessibilityValue(accessibilitySummary)
    }

    // MARK: - Helpers

    /// Charts plot `Double`, so prices are converted here, for drawing only. Money math never uses Double.
    private func dollars(_ price: Price) -> Double {
        Double(price.centsPerBitcoin) / 100
    }

    /// Zoom the y-axis to the visible prices (and the live price line);
    /// the default would start at $0 and flatten every candle.
    private var yDomain: ClosedRange<Double> {
        var lows = visible.map { dollars($0.low) }
        var highs = visible.map { dollars($0.high) }
        if let livePrice {
            lows.append(dollars(livePrice))
            highs.append(dollars(livePrice))
        }
        guard let low = lows.min(), let high = highs.max() else { return 0...1 }
        let padding = max((high - low) * 0.08, 1)
        return (low - padding)...(high + padding)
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
