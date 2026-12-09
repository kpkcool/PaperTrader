//
//  PortfolioView.swift
//  PaperTrader
//

import Domain
import SwiftUI

/// Balances, live total value and profit/loss against the $10,000 start.
struct PortfolioView: View {
    let viewModel: PortfolioViewModel

    var body: some View {
        NavigationStack {
            content
                .navigationTitle("Portfolio")
        }
    }

    @ViewBuilder
    private var content: some View {
        if let wallet = viewModel.wallet {
            List {
                Section {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Total value")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                        Text(viewModel.totalValue.map(MoneyFormat.usd) ?? "—")
                            .font(.largeTitle.weight(.bold).monospacedDigit())
                            .contentTransition(.numericText())
                            .animation(.default, value: viewModel.totalValue)
                        if let pnl = viewModel.profitAndLoss {
                            Text("\(MoneyFormat.signedUSD(pnl)) (\(MoneyFormat.signedPercent(pnl, of: Wallet.starting.usd))) since start")
                                .font(.subheadline.monospacedDigit())
                                .foregroundStyle(pnl.rawValue >= 0 ? .green : .red)
                        }
                    }
                    .padding(.vertical, 4)
                    .accessibilityElement(children: .combine)
                } footer: {
                    valuationNote
                }

                Section("Balances") {
                    LabeledContent("US dollars", value: MoneyFormat.usd(wallet.usd))
                    LabeledContent {
                        VStack(alignment: .trailing) {
                            Text(MoneyFormat.btc(wallet.btc))
                            if let value = viewModel.bitcoinValue {
                                Text("≈ \(MoneyFormat.usd(value))")
                                    .font(.footnote)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    } label: {
                        Text("Bitcoin")
                    }
                }
                .monospacedDigit()
            }
        } else if viewModel.portfolio.loadFailed {
            ContentUnavailableView {
                Label("Couldn't load your portfolio", systemImage: "exclamationmark.triangle")
            } actions: {
                Button("Try again") { Task { await viewModel.portfolio.load() } }
                    .buttonStyle(.borderedProminent)
            }
        } else {
            ProgressView("Loading portfolio…")
        }
    }

    @ViewBuilder
    private var valuationNote: some View {
        if let tick = viewModel.valuationTick {
            if viewModel.isLivePrice {
                Text("Valued at the live price, \(MoneyFormat.usd(tick.price)).")
            } else {
                Text("Offline: valued at the last known price, \(MoneyFormat.usd(tick.price)), from \(tick.receivedAt.formatted(date: .abbreviated, time: .shortened)).")
            }
        } else {
            Text("Waiting for the live price to value your bitcoin.")
        }
    }
}

#Preview {
    let container = AppContainer.preview()
    PortfolioView(viewModel: PortfolioViewModel(market: container.marketStore, portfolio: container.portfolioStore))
}
