//
//  TradeView.swift
//  PaperTrader
//

import Domain
import SwiftUI

/// Main screen: live price, candlestick chart, and the market order form.
/// On iPhone everything is one column; on iPad (regular width) the order form sits beside the chart.
struct TradeView: View {
    @Bindable var viewModel: TradeViewModel
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    var body: some View {
        NavigationStack {
            ScrollView {
                Group {
                    if horizontalSizeClass == .regular {
                        HStack(alignment: .top, spacing: 16) {
                            VStack(spacing: 16) {
                                banner
                                header
                                chart(height: 380)
                            }
                            OrderForm(viewModel: viewModel)
                                .frame(width: 380)
                        }
                        .frame(maxWidth: 1100)
                    } else {
                        VStack(spacing: 16) {
                            banner
                            header
                            chart(height: 240)
                            OrderForm(viewModel: viewModel)
                        }
                    }
                }
                .padding()
                .frame(maxWidth: .infinity)
                .animation(.snappy, value: viewModel.market.notice)
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle(L10n.Tab.trade)
            .navigationBarTitleDisplayMode(.inline)
            .scrollDismissesKeyboard(.interactively)
        }
    }

    @ViewBuilder
    private var banner: some View {
        if let notice = viewModel.market.notice {
            ConnectionBanner(notice: notice) {
                Task { await viewModel.market.retry() }
            }
            .transition(.move(edge: .top).combined(with: .opacity))
        }
    }

    private var header: some View {
        PriceHeader(
            tick: viewModel.displayedTick,
            isLive: viewModel.isPriceLive,
            direction: viewModel.market.priceDirection,
            hourChange: viewModel.hourChange,
            connection: viewModel.market.snapshot.connection
        )
    }

    private func chart(height: CGFloat) -> some View {
        let snapshot = viewModel.market.snapshot
        return Group {
            if hasUsableChart(snapshot) {
                // Always draw candles we have (fresh, streamed, or restored from the cache), and say how
                // fresh they are, instead of replacing them with an error.
                CandlestickChart(candles: snapshot.candles, livePrice: viewModel.livePrice, livePriceColor: liveColor)
                    .overlay(alignment: .topLeading) {
                        if !viewModel.isPriceLive {
                            if let updatedAt = snapshot.lastTick?.receivedAt ?? snapshot.historyUpdatedAt {
                                ChartStatusBadge(text: L10n.Trade.chartUpdated(updatedAt.formatted(date: .omitted, time: .shortened)),
                                                 systemImage: "clock")
                            }
                        } else if snapshot.historyError != nil {
                            ChartStatusBadge(text: L10n.Trade.chartUpdating, isLoading: true)
                        }
                    }
            } else {
                // Nothing to draw yet: what we show depends on why.
                switch snapshot.connection {
                case .offline:
                    chartMessage(title: L10n.Trade.chartOfflineTitle, systemImage: "wifi.slash",
                                 message: L10n.Trade.chartOfflineMessage)
                case .unavailable(.regionBlocked):
                    chartMessage(title: L10n.Trade.chartUnavailableTitle, systemImage: "globe",
                                 message: L10n.Trade.chartRegionBlockedMessage)
                case .unavailable:
                    chartMessage(title: L10n.Trade.chartUnavailableTitle, systemImage: "chart.line.downtrend.xyaxis",
                                 message: L10n.Trade.chartLoadFailedMessage)
                default:
                    // Connecting, reconnecting or live: the history is on its way.
                    ProgressView(L10n.Trade.chartLoading)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
        }
        .frame(height: height)
        .card()
    }

    /// Two streamed candles without their history are not a useful chart; a restored or loaded history is.
    private func hasUsableChart(_ snapshot: MarketSnapshot) -> Bool {
        snapshot.candles.count > 1
            && (snapshot.historyError == nil || snapshot.historyUpdatedAt != nil || snapshot.candles.count > 10)
    }

    private func chartMessage(title: String, systemImage: String, message: String) -> some View {
        ContentUnavailableView {
            Label(title, systemImage: systemImage)
        } description: {
            Text(message)
        } actions: {
            Button(L10n.Common.retry) { Task { await viewModel.market.retry() } }
                .buttonStyle(.bordered)
        }
    }

    private var liveColor: Color {
        guard viewModel.isPriceLive else { return .gray }
        return switch viewModel.market.priceDirection {
        case .up: .tradeGreen
        case .down: .tradeRed
        case .unchanged: .gray
        }
    }
}

/// "⟳ Updating chart…" capsule, the same height as the change pill.
private struct UpdatingBadge: View {
    var body: some View {
        ChartStatusBadge(text: L10n.Trade.chartUpdating, isLoading: true)
    }
}

/// A small capsule describing the chart's freshness: "🕒 Updated 5:49 PM" or "⟳ Updating chart…".
private struct ChartStatusBadge: View {
    let text: String
    var systemImage: String?
    var isLoading = false

    var body: some View {
        HStack(spacing: 6) {
            if isLoading {
                ProgressView()
                    .controlSize(.mini)
            } else if let systemImage {
                Image(systemName: systemImage)
            }
            Text(text)
        }
        .font(.footnote.weight(.semibold))
        .foregroundStyle(.secondary)
        .padding(.horizontal, 10)
        .padding(.vertical, 4)
        .background(Color(.tertiarySystemFill), in: Capsule())
    }
}

// MARK: - Price header

private struct PriceHeader: View {
    let tick: PriceTick?
    /// False while offline or reconnecting: the price is shown grey, as the last known price.
    let isLive: Bool
    let direction: PriceDirection
    let hourChange: (difference: USDCents, reference: USDCents)?
    let connection: ConnectionStatus

    private var price: Price? { tick?.price }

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
                    Text(L10n.Common.bitcoin)
                        .font(.headline)
                    Text(L10n.Trade.pair)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                ConnectionPill(connection: connection)
            }

            HStack(alignment: .firstTextBaseline, spacing: 8) {
                // Before the first tick, a placeholder of the same size holds the space (shown as a grey
                // skeleton), so the chart below does not jump down when the price arrives.
                Text(price.map(MoneyFormat.usd) ?? "$00,000.00")
                    .redacted(reason: price == nil ? .placeholder : [])
                    .font(.system(.largeTitle, design: .rounded, weight: .bold).monospacedDigit())  // scales with Dynamic Type
                    .foregroundStyle(priceColor)
                    .contentTransition(.numericText())
                    .animation(.snappy, value: price)
                    .minimumScaleFactor(0.6)
                    .lineLimit(1)
                if isLive, direction != .unchanged {
                    Image(systemName: direction == .up ? "arrowtriangle.up.fill" : "arrowtriangle.down.fill")
                        .font(.caption)
                        .foregroundStyle(priceColor)
                        .accessibilityHidden(true)
                }
            }

            if isLive, let hourChange {
                ChangePill(difference: hourChange.difference, reference: hourChange.reference, period: L10n.Trade.oneHour)
            } else if isLive {
                // Live price, but the hour of history behind the 1h change is still loading:
                // say so, rather than showing a skeleton that looks stuck.
                UpdatingBadge()
            } else if !isLive, let tick {
                // Same height as the change pill, so nothing below moves when the state changes.
                Label(L10n.Trade.lastKnownPrice(tick.receivedAt.formatted(date: .omitted, time: .shortened)),
                      systemImage: "clock")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(Color(.tertiarySystemFill), in: Capsule())
            } else {
                // Same reason: keep the pill's height reserved until the change can be computed.
                ChangePill(difference: .zero, reference: USDCents(1), period: L10n.Trade.oneHour)
                    .redacted(reason: .placeholder)
                    .accessibilityHidden(true)
            }
        }
        .card()
        .accessibilityElement(children: .combine)
        .accessibilityLabel(accessibilityText)
    }

    private var priceColor: Color {
        guard isLive else { return .secondary }
        return switch direction {
        case .up: .tradeGreen
        case .down: .tradeRed
        case .unchanged: .primary
        }
    }

    /// Built from whole localized sentences (never ", rising" fragments), so translations keep their own grammar.
    private var accessibilityText: String {
        guard let price else { return L10n.Trade.priceNotAvailableAccessibility(connection.label) }
        let priceText = MoneyFormat.usd(price)
        guard isLive else { return L10n.Trade.lastKnownPriceAccessibility(priceText, connection.label) }
        let current = switch direction {
        case .up: L10n.Trade.priceRisingAccessibility(priceText)
        case .down: L10n.Trade.priceFallingAccessibility(priceText)
        case .unchanged: L10n.Trade.priceAccessibility(priceText)
        }
        var sentences = [current]
        if let hourChange {
            let change = MoneyFormat.signedPercent(hourChange.difference, of: hourChange.reference)
            sentences.append(L10n.Trade.hourChangeAccessibility(change))
        }
        sentences.append(connection.label)
        return sentences.joined(separator: " ")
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
            Text(verbatim: "·")
            Text(MoneyFormat.signedPercent(difference, of: reference))
            if let period {
                Text(verbatim: "·")
                Text(period)
                    .foregroundStyle(.secondary)
            }
        }
        .font(.footnote.weight(.semibold).monospacedDigit())
        .foregroundStyle(isUp ? .tradeGreen : .tradeRed)
        .padding(.horizontal, 10)
        .padding(.vertical, 4)
        .background((isUp ? Color.tradeGreen : Color.tradeRed).opacity(0.12), in: Capsule())
    }
}

private struct ConnectionPill: View {
    let connection: ConnectionStatus

    var body: some View {
        HStack(spacing: 5) {
            switch connection {
            case .connecting, .reconnecting:
                // Working on it: a spinner, so the wait never looks stuck.
                ProgressView()
                    .controlSize(.mini)
                    .tint(color)
            default:
                Image(systemName: "circle.fill")
                    .font(.system(size: 7))
                    .symbolEffect(.pulse, isActive: connection == .live)
            }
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

    private var sideColor: Color { viewModel.side == .buy ? .tradeGreen : .tradeRed }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            SidePicker(side: $viewModel.side)
                .onChange(of: viewModel.side) { viewModel.sideChanged() }

            amountField

            // Quick amounts: a share of what this side spends (USD to buy, BTC to sell).
            // The percentage is a number, so it is formatted with a FormatStyle (which places the % sign
            // the way each language does, e.g. "25 %" in French), not looked up as a string.
            HStack(spacing: 8) {
                ForEach([25, 50, 75], id: \.self) { percent in
                    QuickAmountChip(title: (Double(percent) / 100).formatted(.percent)) { viewModel.fill(percent: Int64(percent)) }
                }
                QuickAmountChip(title: L10n.Trade.max) { viewModel.fill(percent: 100) }
            }
            .disabled(viewModel.wallet == nil || viewModel.isExecuting)

            // Re-evaluated every second so the button greys out by itself once the price is > 5s old.
            TimelineView(.periodic(from: .now, by: 1)) { context in
                actionButton(now: context.date)
            }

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
            Text(L10n.Trade.amount)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(.secondary)

            HStack(spacing: 8) {
                TextField(L10n.Trade.amountPlaceholder, text: $viewModel.amountText)
                    .keyboardType(.decimalPad)
                    .focused($amountFocused)
                    .font(.title2.weight(.semibold).monospacedDigit())
                    .accessibilityLabel(amountAccessibilityLabel)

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
                .accessibilityLabel(amountAccessibilityLabel)
                .accessibilityHint(L10n.Trade.switchUnitHint)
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

    private var amountAccessibilityLabel: String {
        viewModel.unit == .usd ? L10n.Trade.amountInUSDAccessibility : L10n.Trade.amountInBitcoinAccessibility
    }

    // MARK: Action

    private func actionButton(now: Date) -> some View {
        Button {
            amountFocused = false
            Task { await viewModel.submit() }
        } label: {
            VStack(spacing: 2) {
                if viewModel.isExecuting {
                    ProgressView()
                        .tint(.white)
                } else if let waiting = viewModel.waitingReason(at: now) {
                    Text(waiting)
                        .font(.headline)
                } else {
                    Text(viewModel.side == .buy ? L10n.Trade.buyBitcoin : L10n.Trade.sellBitcoin)
                        .font(.headline)
                    if let price = viewModel.livePrice {
                        // The order executes at the price at the moment of the tap.
                        Text(L10n.Trade.atPrice(MoneyFormat.usd(price)))
                            .font(.caption.monospacedDigit())
                            .opacity(0.85)
                    }
                }
            }
            .foregroundStyle(isActive(now) ? Color.white : Color.secondary)
            .frame(maxWidth: .infinity, minHeight: 54)
            .background(
                isActive(now) ? AnyShapeStyle(sideColor.gradient) : AnyShapeStyle(Color(.tertiarySystemFill)),
                in: RoundedRectangle(cornerRadius: 16, style: .continuous)
            )
        }
        .buttonStyle(.plain)
        .disabled(!viewModel.canSubmit(at: now))
        .accessibilityLabel(viewModel.side == .buy ? L10n.Trade.buyBitcoin : L10n.Trade.sellBitcoin)
        .accessibilityHint(viewModel.waitingReason(at: now) ?? (viewModel.hasAmount ? "" : L10n.Trade.enterAmountHint))
    }

    /// Tappable, or showing progress: use the side's color.
    private func isActive(_ now: Date) -> Bool { viewModel.canSubmit(at: now) || viewModel.isExecuting }
}

/// Buy / Sell as a two-segment control tinted green or red.
private struct SidePicker: View {
    @Binding var side: TradeSide
    @Namespace private var selection

    var body: some View {
        HStack(spacing: 4) {
            segment(.buy, title: L10n.Common.buy, color: .tradeGreen)
            segment(.sell, title: L10n.Common.sell, color: .tradeRed)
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
                .lineLimit(1)
                .minimumScaleFactor(0.7)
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
    private var sideColor: Color { isBuy ? .tradeGreen : .tradeRed }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            // Header: status, time, close.
            HStack(spacing: 6) {
                Image(systemName: "checkmark.seal.fill")
                    .foregroundStyle(.blue)
                Text(L10n.Trade.orderFilled)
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
                .accessibilityLabel(L10n.Trade.dismiss)
            }

            // What happened, in large type.
            HStack(spacing: 12) {
                Image(systemName: isBuy ? "arrow.down" : "arrow.up")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(sideColor)
                    .frame(width: 40, height: 40)
                    .background(sideColor.opacity(0.15), in: Circle())
                VStack(alignment: .leading, spacing: 0) {
                    Text(isBuy ? L10n.Trade.bought : L10n.Trade.sold)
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
                LabeledContent(L10n.Trade.price, value: MoneyFormat.usd(trade.price))
                LabeledContent(isBuy ? L10n.Trade.totalPaid : L10n.Trade.totalReceived, value: MoneyFormat.usd(trade.usdAmount))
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

#Preview("Light") {
    let container = AppContainer.preview()
    TradeView(viewModel: TradeViewModel(market: container.marketStore, portfolio: container.portfolioStore))
}

#Preview("Dark") {
    let container = AppContainer.preview()
    TradeView(viewModel: TradeViewModel(market: container.marketStore, portfolio: container.portfolioStore))
        .preferredColorScheme(.dark)
}
