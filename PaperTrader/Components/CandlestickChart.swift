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
    /// Color of the live price tag: green/red by the last tick's direction, grey when not live.
    var livePriceColor: Color = .gray

    private var visible: [Candle] { Array(candles.suffix(Self.visibleCount)) }

    var body: some View {
        Chart {
            ForEach(visible) { candle in
                let color = candle.close >= candle.open ? Color.tradeGreen : Color.tradeRed

                RuleMark(
                    x: .value(L10n.Chart.time, candle.openTime, unit: .minute),
                    yStart: .value(L10n.Chart.low, dollars(candle.low)),
                    yEnd: .value(L10n.Chart.high, dollars(candle.high))
                )
                .lineStyle(StrokeStyle(lineWidth: 1))
                .foregroundStyle(color)

                RectangleMark(
                    x: .value(L10n.Chart.time, candle.openTime, unit: .minute),
                    yStart: .value(L10n.Chart.open, dollars(candle.open)),
                    yEnd: .value(L10n.Chart.close, bodyEnd(candle)),
                    width: .ratio(0.7)
                )
                .foregroundStyle(color)
            }

            if let livePrice {
                RuleMark(y: .value(L10n.Chart.livePrice, dollars(livePrice)))
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 3]))
                    .foregroundStyle(livePriceColor.opacity(0.7))
            }
        }
        // Live price tag on the price axis at the right edge, as trading apps do: it never covers
        // candles and reads against the axis labels. Drawn in an overlay because it sits outside the
        // plot area, at the y position Swift Charts reports for the price.
        .chartOverlay { proxy in
            GeometryReader { geometry in
                if let livePrice, let plotAnchor = proxy.plotFrame,
                   let y = proxy.position(forY: dollars(livePrice)) {
                    let plot = geometry[plotAnchor]
                    let axisWidth = max(geometry.size.width - plot.maxX, 0)
                    // Whole dollars, like the axis labels beside it, so it fits the axis column without
                    // being cut off. The exact price (with cents) is in the header.
                    Text(MoneyFormat.usdWholeDollars(livePrice))
                        .font(.caption.weight(.bold).monospacedDigit())
                        .foregroundStyle(.white)
                        .fixedSize()
                        .padding(.horizontal, 5)
                        .padding(.vertical, 2)
                        .background(livePriceColor, in: RoundedRectangle(cornerRadius: 4, style: .continuous))
                        .frame(width: axisWidth, alignment: .leading)
                        .position(x: plot.maxX + axisWidth / 2, y: plot.minY + y)
                        .accessibilityHidden(true)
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
        .accessibilityLabel(L10n.Chart.accessibilityLabel(visible.count))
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
              let low = visible.map(\.low).min(), let high = visible.map(\.high).max() else { return L10n.Chart.noData }
        return L10n.Chart.summary(MoneyFormat.usd(first.open), MoneyFormat.usd(last.close),
                                  MoneyFormat.usd(low), MoneyFormat.usd(high))
    }
}
