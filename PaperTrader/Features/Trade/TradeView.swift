//
//  TradeView.swift
//  PaperTrader
//

import Domain
import SwiftUI

/// Main screen: live price, candlestick chart, and the market order form.
struct TradeView: View {
    @Bindable var viewModel: TradeViewModel

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    PriceHeader(
                        price: viewModel.livePrice,
                        direction: viewModel.market.priceDirection,
                        hourChange: viewModel.hourChange,
                        connection: viewModel.market.snapshot.connection
                    )
                    chart
                    OrderForm(viewModel: viewModel)
                }
                .padding()
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("Trade")
            .navigationBarTitleDisplayMode(.inline)
            .scrollDismissesKeyboard(.interactively)
        }
    }

    @ViewBuilder
    private var chart: some View {
        let snapshot = viewModel.market.snapshot
        Group {
            if !snapshot.candles.isEmpty {
                CandlestickChart(candles: snapshot.candles, livePrice: viewModel.livePrice)
            } else if snapshot.historyError != nil {
                ContentUnavailableView(
                    "Chart unavailable",
                    systemImage: "chart.line.downtrend.xyaxis",
                    description: Text("Price history couldn't be loaded.")
                )
            } else {
                ProgressView("Loading chart…")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .frame(height: 240)
        .card()
    }
}

// MARK: - Price header

private struct PriceHeader: View {
    let price: Price?
    let direction: PriceDirection
    let hourChange: (difference: USDCents, reference: USDCents)?
    let connection: ConnectionStatus

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                Image(systemName: "bitcoinsign")
                    .font(.headline.weight(.bold))
                    .foregroundStyle(.white)
                    .frame(width: 36, height: 36)
                    .background(
                        LinearGradient(colors: [.orange, .yellow], startPoint: .bottomLeading, endPoint: .topTrailing),
                        in: Circle()
                    )
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 0) {
                    Text("Bitcoin")
                        .font(.headline)
                    Text("BTC / USD")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                ConnectionPill(connection: connection)
            }

            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(price.map(MoneyFormat.usd) ?? "—")
                    .font(.system(size: 40, weight: .bold, design: .rounded).monospacedDigit())
                    .foregroundStyle(priceColor)
                    .contentTransition(.numericText())
                    .animation(.snappy, value: price)
                    .minimumScaleFactor(0.6)
                    .lineLimit(1)
                if direction != .unchanged {
                    Image(systemName: direction == .up ? "arrowtriangle.up.fill" : "arrowtriangle.down.fill")
                        .font(.caption)
                        .foregroundStyle(priceColor)
                        .accessibilityHidden(true)
                }
            }

            if let hourChange {
                ChangePill(difference: hourChange.difference, reference: hourChange.reference, period: "1h")
            }
        }
        .card()
        .accessibilityElement(children: .combine)
        .accessibilityLabel(accessibilityText)
    }

    private var priceColor: Color {
        switch direction {
        case .up: .green
        case .down: .red
        case .unchanged: .primary
        }
    }

    private var accessibilityText: String {
        guard let price else { return "Bitcoin price not available yet. \(connection.label)" }
        let trend = switch direction {
        case .up: ", rising"
        case .down: ", falling"
        case .unchanged: ""
        }
        var text = "Bitcoin price \(MoneyFormat.usd(price))\(trend)."
        if let hourChange {
            text += " \(MoneyFormat.signedPercent(hourChange.difference, of: hourChange.reference)) in the last hour."
        }
        return text + " \(connection.label)"
    }
}

/// "▲ $120.40 · 0.24% · 1h" in a tinted capsule.
private struct ChangePill: View {
    let difference: USDCents
    let reference: USDCents
    var period: String?

    private var isUp: Bool { difference.rawValue >= 0 }

    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: isUp ? "arrow.up.right" : "arrow.down.right")
            Text(MoneyFormat.signedUSD(difference))
            Text("·")
            Text(MoneyFormat.signedPercent(difference, of: reference))
            if let period {
                Text("·")
                Text(period)
                    .foregroundStyle(.secondary)
            }
        }
        .font(.footnote.weight(.semibold).monospacedDigit())
        .foregroundStyle(isUp ? .green : .red)
        .padding(.horizontal, 10)
        .padding(.vertical, 4)
        .background((isUp ? Color.green : Color.red).opacity(0.12), in: Capsule())
    }
}

private struct ConnectionPill: View {
    let connection: ConnectionStatus

    var body: some View {
        HStack(spacing: 5) {
            Image(systemName: "circle.fill")
                .font(.system(size: 7))
                .symbolEffect(.pulse, isActive: connection == .live)
            Text(connection.label)
                .lineLimit(1)
        }
        .font(.caption.weight(.medium))
        .foregroundStyle(color)
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(color.opacity(0.12), in: Capsule())
    }

    private var color: Color {
        switch connection {
        case .live: .green
        case .connecting, .reconnecting: .orange
        case .idle, .offline, .unavailable: .secondary
        }
    }
}

// MARK: - Order form

private struct OrderForm: View {
    @Bindable var viewModel: TradeViewModel
    @FocusState private var amountFocused: Bool

    private var sideColor: Color { viewModel.side == .buy ? .green : .red }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            SidePicker(side: $viewModel.side)
                .onChange(of: viewModel.side) { viewModel.sideChanged() }

            amountField

            // Quick amounts: a share of what this side spends (USD to buy, BTC to sell).
            HStack(spacing: 8) {
                ForEach([25, 50, 75], id: \.self) { percent in
                    QuickAmountChip(title: "\(percent)%") { viewModel.fill(percent: Int64(percent)) }
                }
                QuickAmountChip(title: "Max") { viewModel.fill(percent: 100) }
            }
            .disabled(viewModel.wallet == nil || viewModel.isExecuting)

            actionButton

            if let error = viewModel.errorMessage {
                Label(error, systemImage: "exclamationmark.triangle.fill")
                    .font(.footnote)
                    .foregroundStyle(.red)
            }

            if let trade = viewModel.confirmation {
                TradeConfirmation(trade: trade) {
                    withAnimation(.snappy) { viewModel.dismissConfirmation() }
                }
            }
        }
        .card()
        .sensoryFeedback(.success, trigger: viewModel.lastTrade?.id)
        .sensoryFeedback(.error, trigger: viewModel.failureCount)
        .animation(.snappy, value: viewModel.side)
    }

    // MARK: Amount

    private var amountField: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Amount")
                .font(.subheadline.weight(.medium))
                .foregroundStyle(.secondary)

            HStack(spacing: 8) {
                TextField("0.00", text: $viewModel.amountText)
                    .keyboardType(.decimalPad)
                    .focused($amountFocused)
                    .font(.title2.weight(.semibold).monospacedDigit())
                    .accessibilityLabel(viewModel.unit == .usd ? "Amount in US dollars" : "Amount in bitcoin")

                Button { viewModel.toggleUnit() } label: {
                    HStack(spacing: 3) {
                        Text(viewModel.unit == .usd ? "USD" : "BTC")
                        Image(systemName: "arrow.up.arrow.down")
                            .font(.caption2.weight(.bold))
                    }
                    .font(.subheadline.weight(.semibold))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(Color(.secondarySystemGroupedBackground), in: Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Amount in \(viewModel.unit == .usd ? "US dollars" : "bitcoin")")
                .accessibilityHint("Switches between entering US dollars and bitcoin")
            }
            .padding(.leading, 14)
            .padding(.trailing, 8)
            .padding(.vertical, 10)
            .background(Color(.tertiarySystemFill), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(amountFocused ? sideColor : .clear, lineWidth: 1.5)
            }
            .contentShape(Rectangle())
            .onTapGesture { amountFocused = true }

            HStack {
                Text(viewModel.estimate ?? "")
                Spacer()
                if let available = viewModel.availableText {
                    Text(available)
                }
            }
            .font(.footnote.monospacedDigit())
            .foregroundStyle(.secondary)
        }
    }

    // MARK: Action

    private var actionButton: some View {
        Button {
            amountFocused = false
            Task { await viewModel.submit() }
        } label: {
            VStack(spacing: 2) {
                if viewModel.isExecuting {
                    ProgressView()
                        .tint(.white)
                } else if let waiting = viewModel.waitingReason {
                    Text(waiting)
                        .font(.headline)
                } else {
                    Text(viewModel.side == .buy ? "Buy Bitcoin" : "Sell Bitcoin")
                        .font(.headline)
                    if let price = viewModel.livePrice {
                        // The order executes at the price at the moment of the tap.
                        Text("at \(MoneyFormat.usd(price))")
                            .font(.caption.monospacedDigit())
                            .opacity(0.85)
                    }
                }
            }
            .foregroundStyle(isActive ? Color.white : Color.secondary)
            .frame(maxWidth: .infinity, minHeight: 54)
            .background(
                isActive ? AnyShapeStyle(sideColor.gradient) : AnyShapeStyle(Color(.tertiarySystemFill)),
                in: RoundedRectangle(cornerRadius: 16, style: .continuous)
            )
        }
        .buttonStyle(.plain)
        .disabled(!viewModel.canSubmit)
        .accessibilityLabel(viewModel.side == .buy ? "Buy bitcoin" : "Sell bitcoin")
        .accessibilityHint(viewModel.waitingReason ?? (viewModel.hasAmount ? "" : "Enter an amount first"))
    }

    /// Tappable, or showing progress: use the side's color.
    private var isActive: Bool { viewModel.canSubmit || viewModel.isExecuting }
}

/// Buy / Sell as a two-segment control tinted green or red.
private struct SidePicker: View {
    @Binding var side: TradeSide
    @Namespace private var selection

    var body: some View {
        HStack(spacing: 4) {
            segment(.buy, title: "Buy", color: .green)
            segment(.sell, title: "Sell", color: .red)
        }
        .padding(4)
        .background(Color(.tertiarySystemFill), in: Capsule())
    }

    private func segment(_ value: TradeSide, title: String, color: Color) -> some View {
        Button {
            side = value
        } label: {
            Text(title)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(side == value ? .white : .primary)
                .frame(maxWidth: .infinity, minHeight: 36)
                .background {
                    if side == value {
                        Capsule()
                            .fill(color.gradient)
                            .matchedGeometryEffect(id: "selection", in: selection)
                    }
                }
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(side == value ? .isSelected : [])
    }
}

private struct QuickAmountChip: View {
    let title: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.subheadline.weight(.medium))
                .frame(maxWidth: .infinity, minHeight: 34)
                .background(Color(.tertiarySystemFill), in: Capsule())
        }
        .buttonStyle(.plain)
    }
}

/// Receipt shown after a trade fills. Neutral background so it never reads as "buy" (green) or
/// "sell" (red); only the side badge carries the color, matching the History rows.
private struct TradeConfirmation: View {
    let trade: Trade
    let onDismiss: () -> Void

    private var isBuy: Bool { trade.side == .buy }
    private var sideColor: Color { isBuy ? .green : .red }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            // Header: status, time, close.
            HStack(spacing: 6) {
                Image(systemName: "checkmark.seal.fill")
                    .foregroundStyle(.blue)
                Text("Order filled")
                    .font(.subheadline.weight(.semibold))
                Spacer()
                Text(trade.executedAt.formatted(date: .omitted, time: .shortened))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Button(action: onDismiss) {
                    Image(systemName: "xmark")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(.secondary)
                        .frame(width: 24, height: 24)
                        .background(Color(.tertiarySystemFill), in: Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Dismiss")
            }

            // What happened, in large type.
            HStack(spacing: 12) {
                Image(systemName: isBuy ? "arrow.down" : "arrow.up")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(sideColor)
                    .frame(width: 40, height: 40)
                    .background(sideColor.opacity(0.15), in: Circle())
                VStack(alignment: .leading, spacing: 0) {
                    Text(isBuy ? "Bought" : "Sold")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Text(MoneyFormat.btc(trade.btcAmount))
                        .font(.title3.weight(.semibold))
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
            }

            Divider()

            // The numbers, one per row.
            VStack(spacing: 6) {
                LabeledContent("Price", value: MoneyFormat.usd(trade.price))
                LabeledContent(isBuy ? "Total paid" : "Total received", value: MoneyFormat.usd(trade.usdAmount))
            }
            .font(.subheadline)
        }
        .monospacedDigit()
        .padding(14)
        .background(Color(.tertiarySystemFill), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .transition(.opacity.combined(with: .move(edge: .bottom)))
        // `.contain` (not `.combine`) keeps the Dismiss button reachable as its own VoiceOver element.
        .accessibilityElement(children: .contain)
    }
}

#Preview {
    let container = AppContainer.preview()
    TradeView(viewModel: TradeViewModel(market: container.marketStore, portfolio: container.portfolioStore))
}
