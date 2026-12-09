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
                VStack(alignment: .leading, spacing: 20) {
                    PriceHeader(
                        price: viewModel.livePrice,
                        direction: viewModel.market.priceDirection,
                        connection: viewModel.market.snapshot.connection
                    )
                    chart
                    OrderForm(viewModel: viewModel)
                }
                .padding()
            }
            .navigationTitle("BTC / USD")
            .scrollDismissesKeyboard(.interactively)
        }
    }

    @ViewBuilder
    private var chart: some View {
        let snapshot = viewModel.market.snapshot
        Group {
            if !snapshot.candles.isEmpty {
                CandlestickChart(candles: snapshot.candles)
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
        .frame(height: 260)
    }
}

// MARK: - Price header

private struct PriceHeader: View {
    let price: Price?
    let direction: PriceDirection
    let connection: ConnectionStatus

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                Text(price.map(MoneyFormat.usd) ?? "—")
                    .font(.largeTitle.weight(.bold).monospacedDigit())
                    .contentTransition(.numericText())
                    .animation(.default, value: price)
                if direction != .unchanged {
                    Image(systemName: direction == .up ? "arrow.up" : "arrow.down")
                        .font(.title2.weight(.semibold))
                        .accessibilityHidden(true)
                }
            }
            .foregroundStyle(priceColor)

            Label(connection.label, systemImage: connection == .live ? "circle.fill" : "circle")
                .font(.footnote)
                .foregroundStyle(connection == .live ? .green : .secondary)
                .labelStyle(.titleAndIcon)
                .imageScale(.small)
        }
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
        return "Bitcoin price \(MoneyFormat.usd(price))\(trend). \(connection.label)"
    }
}

// MARK: - Order form

private struct OrderForm: View {
    @Bindable var viewModel: TradeViewModel
    @FocusState private var amountFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Picker("Amount in", selection: $viewModel.unit) {
                Text("USD").tag(OrderAmount.Unit.usd)
                Text("BTC").tag(OrderAmount.Unit.btc)
            }
            .pickerStyle(.segmented)
            .onChange(of: viewModel.unit) { viewModel.unitChanged() }

            HStack {
                TextField(viewModel.unit == .usd ? "Amount in USD" : "Amount in BTC", text: $viewModel.amountText)
                    .keyboardType(.decimalPad)
                    .focused($amountFocused)
                    .font(.title3.monospacedDigit())
                    .textFieldStyle(.roundedBorder)
                    .accessibilityLabel(viewModel.unit == .usd ? "Amount in US dollars" : "Amount in bitcoin")

                Button("Max") { viewModel.fillMax() }
                    .buttonStyle(.bordered)
                    .disabled(viewModel.wallet == nil || viewModel.isExecuting)
                    .accessibilityHint(viewModel.unit == .usd ? "Fills in all your US dollars" : "Fills in all your bitcoin")
            }

            if let estimate = viewModel.estimate {
                Text(estimate)
                    .font(.subheadline.monospacedDigit())
                    .foregroundStyle(.secondary)
            }

            if let wallet = viewModel.wallet {
                Text("Available: \(MoneyFormat.usd(wallet.usd)) · \(MoneyFormat.btc(wallet.btc))")
                    .font(.footnote.monospacedDigit())
                    .foregroundStyle(.secondary)
            }

            HStack(spacing: 12) {
                orderButton(.buy)
                orderButton(.sell)
            }

            if let error = viewModel.errorMessage {
                Label(error, systemImage: "exclamationmark.triangle.fill")
                    .font(.footnote)
                    .foregroundStyle(.red)
            }

            if let trade = viewModel.lastTrade {
                TradeConfirmation(trade: trade)
            }
        }
    }

    private func orderButton(_ side: TradeSide) -> some View {
        Button {
            amountFocused = false
            Task { await viewModel.submit(side) }
        } label: {
            Group {
                if viewModel.executingSide == side {
                    ProgressView()
                } else {
                    Text(side == .buy ? "Buy" : "Sell")
                }
            }
            .font(.headline)
            .frame(maxWidth: .infinity, minHeight: 32)
        }
        .buttonStyle(.borderedProminent)
        .tint(side == .buy ? .green : .red)
        .disabled(!viewModel.canSubmit)
        .accessibilityLabel(side == .buy ? "Buy bitcoin" : "Sell bitcoin")
    }
}

private struct TradeConfirmation: View {
    let trade: Trade

    var body: some View {
        Label {
            Text("\(trade.side == .buy ? "Bought" : "Sold") \(MoneyFormat.btc(trade.btcAmount)) for \(MoneyFormat.usd(trade.usdAmount)) at \(MoneyFormat.usd(trade.price))")
        } icon: {
            Image(systemName: "checkmark.circle.fill")
                .foregroundStyle(.green)
        }
        .font(.footnote)
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.green.opacity(0.12), in: RoundedRectangle(cornerRadius: 10))
    }
}

#Preview {
    let container = AppContainer.preview()
    TradeView(viewModel: TradeViewModel(market: container.marketStore, portfolio: container.portfolioStore))
}
